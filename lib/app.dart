// 앱 루트 — MaterialApp + 라이트/다크 자동 테마 + 홈(런처) 화면 연결.

import 'package:flutter/material.dart';

import 'models/settings.dart';
import 'screens/home_screen.dart';
import 'services/app_repository.dart';
import 'services/settings_repository.dart';
import 'theme/app_theme.dart';

class BuilderApp extends StatelessWidget {
  final SettingsRepository settingsRepo;
  final AppRepository appRepo;
  final Settings settings;

  const BuilderApp({
    super.key,
    required this.settingsRepo,
    required this.appRepo,
    required this.settings,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '온더플라이',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system, // 시스템 라이트/다크 자동 전환
      home: HomeScreen(
        appRepo: appRepo,
        settingsRepo: settingsRepo,
        settings: settings,
      ),
    );
  }
}
