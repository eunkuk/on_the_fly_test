// SettingsRepository 의 레거시 평문 키 → 시큐어 영역 이전 로직 검증.
// 멱등성 + 실패 안전성(유일한 키 사본을 잃지 않음)을 보장한다.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:onthefly/constants.dart';
import 'package:onthefly/models/settings.dart';
import 'package:onthefly/services/secure_store.dart';
import 'package:onthefly/services/settings_repository.dart';

/// 인메모리 가짜 SecureStore — 플랫폼(Keystore) 호출 없이 동작을 검증.
class _FakeSecure extends SecureStore {
  String? stored;
  final bool failWrite;
  _FakeSecure({this.stored, this.failWrite = false});

  @override
  Future<String?> readApiKey() async => stored;

  @override
  Future<void> writeApiKey(String key) async {
    if (failWrite) throw Exception('write failed');
    stored = key.isEmpty ? null : key;
  }

  @override
  Future<void> deleteApiKey() async => stored = null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('레거시 평문 키를 시큐어로 이전하고 prefs에서 제거', () async {
    SharedPreferences.setMockInitialValues({'cfg.apiKey': 'legacy-123'});
    final prefs = await SharedPreferences.getInstance();
    final secure = _FakeSecure();
    final repo = SettingsRepository(prefs, secure);

    final s = await repo.load();

    expect(s.apiKey, 'legacy-123');
    expect(secure.stored, 'legacy-123');
    expect(prefs.getString(kLegacyApiKeyPref), isNull); // 평문 제거됨
    expect(prefs.getBool(kKeyMigratedV2), isTrue);
  });

  test('이미 이전됨 → 재호출은 멱등(no-op)', () async {
    SharedPreferences.setMockInitialValues({
      kKeyMigratedV2: true,
      'cfg.apiKey': 'should-not-touch',
    });
    final prefs = await SharedPreferences.getInstance();
    final secure = _FakeSecure(stored: 'real-key');
    final repo = SettingsRepository(prefs, secure);

    final migrated = await repo.migrateKeyIfNeeded();
    expect(migrated, isFalse);
    expect(prefs.getString('cfg.apiKey'), 'should-not-touch'); // 손대지 않음

    final s = await repo.load();
    expect(s.apiKey, 'real-key'); // 시큐어 값 사용
  });

  test('시큐어 쓰기 실패 → 평문 유지, 플래그 미설정(다음 실행 재시도)', () async {
    SharedPreferences.setMockInitialValues({'cfg.apiKey': 'legacy-xyz'});
    final prefs = await SharedPreferences.getInstance();
    final secure = _FakeSecure(failWrite: true);
    final repo = SettingsRepository(prefs, secure);

    final migrated = await repo.migrateKeyIfNeeded();

    expect(migrated, isFalse);
    expect(prefs.getString(kLegacyApiKeyPref), 'legacy-xyz'); // 유일 사본 유지
    expect(prefs.getBool(kKeyMigratedV2), isNull); // 미설정
  });

  test('이전할 평문 없음 → 플래그만 설정', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final repo = SettingsRepository(prefs, _FakeSecure());

    final migrated = await repo.migrateKeyIfNeeded();

    expect(migrated, isFalse);
    expect(prefs.getBool(kKeyMigratedV2), isTrue);
  });

  test('save → 키는 시큐어, prefs에는 평문 키가 없음', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final secure = _FakeSecure();
    final repo = SettingsRepository(prefs, secure);

    final s = await repo.load();
    s.apiKey = 'new-secret';
    await repo.save(s);

    expect(secure.stored, 'new-secret');
    expect(prefs.getString(kLegacyApiKeyPref), isNull);
  });

  test('maxTokens 미설정 시 공급자별 권장 최대 기본값 사용', () async {
    SharedPreferences.setMockInitialValues({'cfg.provider': 'anthropic'});
    final prefs = await SharedPreferences.getInstance();
    final s = Settings.load(prefs);
    expect(s.provider, Provider.anthropic);
    expect(s.maxTokens, kProviders[Provider.anthropic]!.maxTokens);
  });

  test('기본(openai) maxTokens 는 공급자 권장 최대', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final s = Settings.load(prefs);
    expect(s.maxTokens, kProviders[Provider.openai]!.maxTokens);
  });
}
