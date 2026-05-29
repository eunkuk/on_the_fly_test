// 앱 저장소 — 앱별 JSON 파일 + 메타데이터 인덱스(index.json).
//
// - 본문(html/wiki)은 앱별 파일(apps/<id>.json)에 저장 → prefs 비대화/잼 방지.
// - 그리드는 index.json(메타만)으로 렌더, 본문은 탭 시 lazy 로드.
// - 모든 쓰기는 temp 파일 → rename 으로 원자적 처리(빌드 중 크래시 시 손상 방지).
// - 레거시 단일 HTML(state.html)을 앱 1개로 1회 이전(멱등).

import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../models/feature_app.dart';

class AppRepository {
  final SharedPreferences prefs;
  final Directory? _baseDirOverride; // 테스트용 주입
  late final Directory _dir;
  late final Directory _appsDir;
  final List<AppMeta> _index = [];
  int _seq = 0;

  AppRepository(this.prefs, {Directory? baseDir}) : _baseDirOverride = baseDir;

  /// 순서가 보존된 메타데이터 목록(읽기 전용).
  List<AppMeta> get apps => List.unmodifiable(_index);

  Future<void> init() async {
    final base = _baseDirOverride ?? await getApplicationDocumentsDirectory();
    _dir = Directory('${base.path}/onthefly');
    _appsDir = Directory('${_dir.path}/apps');
    await _appsDir.create(recursive: true);
    await _loadIndex();
    await migrateLegacyStateIfNeeded();
  }

  File get _indexFile => File('${_dir.path}/index.json');
  File _appFile(String id) => File('${_appsDir.path}/$id.json');

  Future<void> _loadIndex() async {
    _index.clear();
    if (!await _indexFile.exists()) return;
    try {
      final data = jsonDecode(await _indexFile.readAsString());
      final list = (data['apps'] as List?) ?? const [];
      for (final m in list) {
        _index.add(AppMeta.fromJson(Map<String, dynamic>.from(m as Map)));
      }
    } catch (_) {
      _index.clear(); // 인덱스 손상 시 빈 상태로(앱 파일 자체는 보존).
    }
  }

  Future<void> _saveIndex() async {
    final data = {
      'schemaVersion': kSchemaVersion,
      'apps': _index.map((m) => m.toJson()).toList(),
    };
    await _writeAtomic(_indexFile, jsonEncode(data));
  }

  Future<void> _writeAtomic(File f, String content) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(content, flush: true);
    try {
      await tmp.rename(f.path); // POSIX: 원자적 교체
    } on FileSystemException {
      // Windows: 대상이 존재하면 rename 실패 → 삭제 후 rename.
      if (await f.exists()) await f.delete();
      await tmp.rename(f.path);
    }
  }

  Future<FeatureApp> load(String id) async {
    final data = jsonDecode(await _appFile(id).readAsString());
    return FeatureApp.fromJson(Map<String, dynamic>.from(data as Map));
  }

  String _newId() {
    // DNS 라벨 안전(숫자). 동일 마이크로초 충돌 방지용 시퀀스 부가.
    return '${DateTime.now().microsecondsSinceEpoch}${_seq++}';
  }

  Future<FeatureApp> create({
    required String name,
    required String icon,
    required String html,
    required String wiki,
  }) async {
    final now = DateTime.now();
    final app = FeatureApp(
      id: _newId(),
      name: name,
      icon: icon,
      html: html,
      wiki: wiki,
      createdAt: now,
      updatedAt: now,
    );
    await _writeAtomic(_appFile(app.id), jsonEncode(app.toJson()));
    _index.add(app.meta);
    await _saveIndex();
    return app;
  }

  Future<void> update(FeatureApp app) async {
    app.updatedAt = DateTime.now();
    await _writeAtomic(_appFile(app.id), jsonEncode(app.toJson()));
    final i = _index.indexWhere((m) => m.id == app.id);
    if (i >= 0) {
      _index[i] = app.meta;
    } else {
      _index.add(app.meta);
    }
    await _saveIndex();
  }

  Future<void> delete(String id) async {
    final f = _appFile(id);
    if (await f.exists()) await f.delete();
    _index.removeWhere((m) => m.id == id);
    await _saveIndex();
  }

  /// 삭제 취소용 — 앱 파일을 재기록하고 인덱스 원위치(at)에 메타를 다시 삽입.
  Future<void> restore(FeatureApp app, {int? at}) async {
    await _writeAtomic(_appFile(app.id), jsonEncode(app.toJson()));
    _index.removeWhere((m) => m.id == app.id); // 중복 방지
    if (at != null && at >= 0 && at <= _index.length) {
      _index.insert(at, app.meta);
    } else {
      _index.add(app.meta);
    }
    await _saveIndex();
  }

  Future<void> reorder(List<String> idsInOrder) async {
    _index.sort(
        (a, b) => idsInOrder.indexOf(a.id).compareTo(idsInOrder.indexOf(b.id)));
    await _saveIndex();
  }

  /// 레거시 단일 HTML(state.html/state.wiki)을 앱 1개로 1회 이전. 멱등.
  Future<bool> migrateLegacyStateIfNeeded() async {
    if (prefs.getBool(kKeyAppsMigratedV2) ?? false) return false;

    final legacyHtml = prefs.getString(kKeyHtml);
    final hasLegacy = legacyHtml != null &&
        legacyHtml.trim().isNotEmpty &&
        legacyHtml != kSeedHtml;

    if (!hasLegacy || _index.isNotEmpty) {
      await prefs.setBool(kKeyAppsMigratedV2, true);
      return false;
    }

    final legacyWiki = prefs.getString(kKeyWiki) ?? '';
    await create(name: '기존 앱', icon: '📦', html: legacyHtml, wiki: legacyWiki);
    await prefs.remove(kKeyHtml);
    await prefs.remove(kKeyWiki);
    await prefs.setBool(kKeyAppsMigratedV2, true);
    return true;
  }
}
