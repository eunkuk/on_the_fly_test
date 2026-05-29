// API Key 시큐어 저장 — flutter_secure_storage(Android Keystore / iOS Keychain).
//
// 기본 옵션은 Keystore 기반 암호화(AES-GCM + RSA)를 사용한다.
// 읽기 실패가 앱 시작을 막지 않도록 read 는 예외를 삼키고 null 을 반환한다.

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureStore {
  static const String _kApiKey = 'apiKey';

  final FlutterSecureStorage _storage;

  SecureStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  Future<String?> readApiKey() async {
    try {
      return await _storage.read(key: _kApiKey);
    } catch (_) {
      // 키스토어 손상/복원 등으로 실패해도 앱은 '키 없음'으로 계속 동작.
      return null;
    }
  }

  Future<void> writeApiKey(String key) async {
    if (key.isEmpty) {
      await deleteApiKey();
      return;
    }
    await _storage.write(key: _kApiKey, value: key);
  }

  Future<void> deleteApiKey() async {
    try {
      await _storage.delete(key: _kApiKey);
    } catch (_) {
      // 삭제 실패는 무시(다음 쓰기에서 덮어씀).
    }
  }
}
