// 진입점 — prefs 로드 후 앱 실행.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'constants.dart';
import 'models/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final settings = Settings.load(prefs);
  final html = prefs.getString(kKeyHtml) ?? kSeedHtml;
  final wiki = prefs.getString(kKeyWiki) ?? '';
  runApp(BuilderApp(
    prefs: prefs,
    settings: settings,
    initialHtml: html,
    initialWiki: wiki,
  ));
}
