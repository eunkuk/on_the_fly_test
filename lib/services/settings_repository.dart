// 설정 저장소 — 비밀이 아닌 설정은 prefs, API Key 는 SecureStore.
// 레거시 평문 키(cfg.apiKey)를 시큐어 영역으로 1회 이전한다(멱등·실패 안전).

import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';
import '../models/settings.dart';
import 'secure_store.dart';

class SettingsRepository {
  final SharedPreferences prefs;
  final SecureStore secure;

  SettingsRepository(this.prefs, this.secure);

  Future<Settings> load() async {
    final s = Settings.load(prefs); // apiKey 는 ''로 초기화됨
    await migrateKeyIfNeeded();
    s.apiKey = await secure.readApiKey() ?? '';
    return s;
  }

  Future<void> save(Settings s) async {
    await s.save(prefs); // 비밀이 아닌 설정(apiKey 제외)
    await secure.writeApiKey(s.apiKey); // 키는 시큐어 영역
  }

  /// 레거시 평문 키를 시큐어로 1회 이전. 멱등 · 실패 안전.
  /// 반환값: 실제로 이전을 수행했으면 true.
  Future<bool> migrateKeyIfNeeded() async {
    if (prefs.getBool(kKeyMigratedV2) ?? false) return false;

    final legacy = prefs.getString(kLegacyApiKeyPref);
    if (legacy == null || legacy.isEmpty) {
      // 이전할 평문 없음 — 플래그만 세팅(다음부터 건너뜀).
      await prefs.setBool(kKeyMigratedV2, true);
      return false;
    }

    try {
      await secure.writeApiKey(legacy);
    } catch (_) {
      // 시큐어 쓰기 실패 → 유일한 키 사본(평문)을 삭제하지 않고 플래그도 미설정.
      // 다음 실행에서 재시도한다.
      return false;
    }

    await prefs.remove(kLegacyApiKeyPref); // 쓰기 성공 후에만 평문 제거
    await prefs.setBool(kKeyMigratedV2, true);
    return true;
  }
}
