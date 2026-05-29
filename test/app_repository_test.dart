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
