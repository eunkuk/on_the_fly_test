// 앱 루트 — MaterialApp + 테마 + 홈 화면 연결.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/settings.dart';
import 'screens/builder_home.dart';

class BuilderApp extends StatelessWidget {
  final SharedPreferences prefs;
  final Settings settings;
  final String initialHtml;
  final String initialWiki;

  const BuilderApp({
    super.key,
    required this.prefs,
    required this.settings,
    required this.initialHtml,
    required this.initialWiki,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '온더플라이 앱 빌더',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF3D5AFE),
      ),
      home: BuilderHome(
        prefs: prefs,
        settings: settings,
        initialHtml: initialHtml,
        initialWiki: initialWiki,
      ),
    );
  }
}
