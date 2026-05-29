// FeatureApp JSON 왕복 + AppRepository CRUD/순서/레거시 마이그레이션 검증.
// 파일 저장은 임시 디렉터리에 격리(플랫폼 path_provider 미사용).

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:onthefly/models/feature_app.dart';
import 'package:onthefly/services/app_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('onthefly_t'));
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<AppRepository> newRepo([Map<String, Object>? seed]) async {
    SharedPreferences.setMockInitialValues(seed ?? {});
    final prefs = await SharedPreferences.getInstance();
    final repo = AppRepository(prefs, baseDir: tmp);
    await repo.init();
    return repo;
  }

  test('FeatureApp JSON 왕복', () {
    final now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final a = FeatureApp(
      id: '1',
      name: '메모',
      icon: '📝',
      html: '<x>',
      wiki: 'w',
      createdAt: now,
      updatedAt: now,
    );
    final b = FeatureApp.fromJson(jsonDecode(jsonEncode(a.toJson())));
    expect(b.id, '1');
    expect(b.name, '메모');
    expect(b.icon, '📝');
    expect(b.html, '<x>');
    expect(b.wiki, 'w');
    expect(b.createdAt, now);
    expect(b.updatedAt, now);
    expect(b.history, isEmpty);
  });

  test('AppVersion JSON 왕복 + FeatureApp history 직렬화', () {
    final t = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    final v = AppVersion(
        html: '<v1>', wiki: 'w1', name: '메모', icon: '📝', savedAt: t);
    final v2 = AppVersion.fromJson(jsonDecode(jsonEncode(v.toJson())));
    expect(v2.html, '<v1>');
    expect(v2.savedAt, t);
    expect(v2.icon, '📝');

    final app = FeatureApp(
      id: '1',
      name: 'a',
      icon: '📝',
      html: 'cur',
      wiki: 'cw',
      createdAt: t,
      updatedAt: t,
      history: [v],
    );
    final back = FeatureApp.fromJson(jsonDecode(jsonEncode(app.toJson())));
    expect(back.history.length, 1);
    expect(back.history.first.html, '<v1>');
  });

  test('pushVersion 이 상한을 넘으면 오래된 것 절단', () {
    final t = DateTime.fromMillisecondsSinceEpoch(0);
    final app = FeatureApp(
      id: '1',
      name: 'a',
      icon: '📝',
      html: 'h',
      wiki: '',
      createdAt: t,
      updatedAt: t,
    );
    for (var i = 0; i < 25; i++) {
      app.pushVersion(
        AppVersion(html: 'v$i', wiki: '', name: 'a', icon: '📝', savedAt: t),
        max: 20,
      );
    }
    expect(app.history.length, 20);
    expect(app.history.first.html, 'v24'); // 최신이 맨 앞
    expect(app.history.last.html, 'v5'); // v0~v4 절단
  });

  test('create/load/update/delete + 인덱스 영속', () async {
    final repo = await newRepo();
    final a = await repo.create(name: '메모', icon: '📝', html: '<a>', wiki: 'wa');
    final b =
        await repo.create(name: '캘린더', icon: '📅', html: '<b>', wiki: 'wb');
    expect(repo.apps.length, 2);

    final loaded = await repo.load(a.id);
    expect(loaded.html, '<a>');

    loaded.html = '<a2>';
    await repo.update(loaded);
    expect((await repo.load(a.id)).html, '<a2>');

    // 새 인스턴스로 인덱스 영속 확인.
    final repo2 = AppRepository(repo.prefs, baseDir: tmp);
    await repo2.init();
    expect(repo2.apps.length, 2);
    expect(repo2.apps.map((m) => m.id), containsAll([a.id, b.id]));

    await repo2.delete(a.id);
    final repo3 = AppRepository(repo.prefs, baseDir: tmp);
    await repo3.init();
    expect(repo3.apps.length, 1);
    expect(repo3.apps.first.id, b.id);
  });

  test('reorder 가 인덱스 순서를 영속', () async {
    final repo = await newRepo();
    final a = await repo.create(name: 'a', icon: '📝', html: 'a', wiki: '');
    final b = await repo.create(name: 'b', icon: '📅', html: 'b', wiki: '');
    final c = await repo.create(name: 'c', icon: '✅', html: 'c', wiki: '');
    await repo.reorder([c.id, a.id, b.id]);
    expect(repo.apps.map((m) => m.id).toList(), [c.id, a.id, b.id]);
  });

  test('delete → restore 가 파일 + 인덱스(원위치) 복구', () async {
    final repo = await newRepo();
    final a = await repo.create(name: 'a', icon: '📝', html: '<a>', wiki: '');
    final b = await repo.create(name: 'b', icon: '📅', html: '<b>', wiki: '');
    await repo.create(name: 'c', icon: '✅', html: '<c>', wiki: '');

    final idx = repo.apps.indexWhere((m) => m.id == b.id); // 1
    final loaded = await repo.load(b.id);
    await repo.delete(b.id);
    expect(repo.apps.length, 2);

    await repo.restore(loaded, at: idx);
    expect(repo.apps.length, 3);
    expect(repo.apps[idx].id, b.id); // 원위치 복구
    expect((await repo.load(b.id)).html, '<b>');
    expect(a.id, isNotNull);

    // 영속 확인.
    final repo2 = AppRepository(repo.prefs, baseDir: tmp);
    await repo2.init();
    expect(repo2.apps.length, 3);
    expect(repo2.apps[idx].id, b.id);
  });

  test('레거시 state.html → 앱 1개로 이전(멱등)', () async {
    final repo = await newRepo({
      'state.html': '<html><body>legacy</body></html>',
      'state.wiki': '# legacy wiki',
    });
    expect(repo.apps.length, 1);
    final app = await repo.load(repo.apps.first.id);
    expect(app.html, contains('legacy'));
    expect(app.wiki, contains('legacy wiki'));
    expect(repo.prefs.getString('state.html'), isNull);
    expect(repo.prefs.getBool('apps.migratedV2'), isTrue);

    // 재init 멱등 — 중복 생성 없음.
    final repo2 = AppRepository(repo.prefs, baseDir: tmp);
    await repo2.init();
    expect(repo2.apps.length, 1);
  });
}
