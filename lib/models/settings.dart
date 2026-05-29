// 설정 모델 (영속) — 공급자/모델/키/온도/토큰/페르소나/하네스/확인모드.

import 'package:shared_preferences/shared_preferences.dart';

import '../constants.dart';

// SharedPreferences 키 (설정 전용, 모듈 비공개).
const String _kProvider = 'cfg.provider';
const String _kModel = 'cfg.model';
const String _kApiKey = 'cfg.apiKey';
const String _kTemp = 'cfg.temperature';
const String _kMaxTokens = 'cfg.maxTokens';
const String _kPersonaName = 'cfg.personaName';
const String _kPersonaText = 'cfg.personaText';
const String _kHarness = 'cfg.harness';
const String _kConfirm = 'cfg.confirmMode';

class Settings {
  Provider provider;
  String model;
  String apiKey;
  double temperature;
  int maxTokens;
  String personaName;
  String personaText;
  String harness; // 비우면 런타임에 기본값 사용
  bool confirmMode;

  Settings({
    required this.provider,
    required this.model,
    required this.apiKey,
    required this.temperature,
    required this.maxTokens,
    required this.personaName,
    required this.personaText,
    required this.harness,
    required this.confirmMode,
  });

  String get effectiveHarness =>
      harness.trim().isEmpty ? kDefaultHarness : harness;

  /// 최종 시스템 프롬프트 = 하네스(규칙) + 페르소나(정체성).
  String get systemPrompt =>
      '$effectiveHarness\n\n[Design Persona]\n$personaText';

  static Settings load(SharedPreferences p) {
    final provName = p.getString(_kProvider) ?? Provider.openai.name;
    final provider = Provider.values.firstWhere(
      (e) => e.name == provName,
      orElse: () => Provider.openai,
    );
    return Settings(
      provider: provider,
      model: p.getString(_kModel) ?? kProviders[provider]!.defaultModel,
      apiKey: p.getString(_kApiKey) ?? '',
      temperature: p.getDouble(_kTemp) ?? 0.7,
      maxTokens: p.getInt(_kMaxTokens) ?? 8192,
      personaName: p.getString(_kPersonaName) ?? kDefaultPersonaName,
      personaText:
          p.getString(_kPersonaText) ?? kPersonaPresets[kDefaultPersonaName]!,
      harness: p.getString(_kHarness) ?? '',
      confirmMode: p.getBool(_kConfirm) ?? false,
    );
  }

  Future<void> save(SharedPreferences p) async {
    await p.setString(_kProvider, provider.name);
    await p.setString(_kModel, model);
    await p.setString(_kApiKey, apiKey);
    await p.setDouble(_kTemp, temperature);
    await p.setInt(_kMaxTokens, maxTokens);
    await p.setString(_kPersonaName, personaName);
    await p.setString(_kPersonaText, personaText);
    await p.setString(_kHarness, harness);
    await p.setBool(_kConfirm, confirmMode);
  }

  Settings copy() => Settings(
        provider: provider,
        model: model,
        apiKey: apiKey,
        temperature: temperature,
        maxTokens: maxTokens,
        personaName: personaName,
        personaText: personaText,
        harness: harness,
        confirmMode: confirmMode,
      );
}
