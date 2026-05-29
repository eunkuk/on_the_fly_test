// 진입점 — prefs/시큐어/앱 저장소 초기화 후 앱 실행.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'services/app_repository.dart';
import 'services/secure_store.dart';
import 'services/settings_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final settingsRepo = SettingsRepository(prefs, SecureStore());
  final settings = await settingsRepo.load();

  final appRepo = AppRepository(prefs);
  await appRepo.init(); // 인덱스 로드 + 레거시 단일 HTML 1회 이전

  runApp(BuilderApp(
    settingsRepo: settingsRepo,
    appRepo: appRepo,
    settings: settings,
  ));
}
