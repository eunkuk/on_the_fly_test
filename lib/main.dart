// 진입점 — prefs + 시큐어 스토리지 로드 후 앱 실행.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'constants.dart';
import 'services/secure_store.dart';
import 'services/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settingsRepo = SettingsRepository(prefs, SecureStore());
  // load(): 비밀 아닌 설정 + 시큐어 키 주입 + 레거시 평문 키 1회 이전.
  final settings = await settingsRepo.load();
  final html = prefs.getString(kKeyHtml) ?? kSeedHtml;
  final wiki = prefs.getString(kKeyWiki) ?? '';
  runApp(BuilderApp(
    prefs: prefs,
    settingsRepo: settingsRepo,
    settings: settings,
    initialHtml: html,
    initialWiki: wiki,
  ));
}
