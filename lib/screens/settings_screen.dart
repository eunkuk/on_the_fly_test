// 설정 화면 — 공급자/모델/키/온도/토큰/페르소나/하네스/확인모드 편집.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants.dart';
import '../models/settings.dart';
import '../services/llm_client.dart';

class SettingsScreen extends StatefulWidget {
  final Settings initial;
  const SettingsScreen({super.key, required this.initial});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Provider _provider = widget.initial.provider;
  late double _temperature = widget.initial.temperature;
  late String _personaName = widget.initial.personaName;
  late bool _confirmMode = widget.initial.confirmMode;
  bool _obscure = true;

  late final TextEditingController _model =
      TextEditingController(text: widget.initial.model);
  late final TextEditingController _apiKey =
      TextEditingController(text: widget.initial.apiKey);
  late final TextEditingController _maxTokens =
      TextEditingController(text: widget.initial.maxTokens.toString());
  late final TextEditingController _personaText =
      TextEditingController(text: widget.initial.personaText);
  late final TextEditingController _harness =
      TextEditingController(text: widget.initial.harness);

  static const String _customPersona = '커스텀';

  @override
  void dispose() {
    _model.dispose();
    _apiKey.dispose();
    _maxTokens.dispose();
    _personaText.dispose();
    _harness.dispose();
    super.dispose();
  }

  void _onProviderChanged(Provider? p) {
    if (p == null) return;
    setState(() {
      _provider = p;
      // 공급자를 바꾸면 모델명과 최대 토큰을 해당 공급자 기본값으로 자동 설정.
      _model.text = kProviders[p]!.defaultModel;
      _maxTokens.text = kProviders[p]!.maxTokens.toString();
    });
  }

  void _onPersonaSelected(String? name) {
    if (name == null) return;
    setState(() {
      _personaName = name;
      if (name != _customPersona && kPersonaPresets.containsKey(name)) {
        _personaText.text = kPersonaPresets[name]!;
      }
    });
  }

  void _onPersonaTextChanged(String text) {
    // 프리셋 텍스트와 달라지면 "커스텀"으로 표시.
    final matchesCurrentPreset = kPersonaPresets[_personaName] == text;
    if (!matchesCurrentPreset && _personaName != _customPersona) {
      setState(() => _personaName = _customPersona);
    }
  }

  void _resetDefaultsKeepKey() {
    setState(() {
      _provider = Provider.openai;
      _model.text = kProviders[Provider.openai]!.defaultModel;
      _temperature = 0.7;
      _maxTokens.text = kProviders[Provider.openai]!.maxTokens.toString();
      _personaName = kDefaultPersonaName;
      _personaText.text = kPersonaPresets[kDefaultPersonaName]!;
      _harness.text = '';
      _confirmMode = false;
      // API Key 는 유지.
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('기본값으로 초기화했습니다 (API Key 유지).')),
    );
  }

  void _save() {
    final result = Settings(
      provider: _provider,
      model: _model.text.trim().isEmpty
          ? kProviders[_provider]!.defaultModel
          : _model.text.trim(),
      apiKey: _apiKey.text,
      temperature: _temperature,
      maxTokens: int.tryParse(_maxTokens.text.trim()) ??
          kProviders[_provider]!.maxTokens,
      // 텍스트가 비면 기본 페르소나(이름+내용)로 일관되게 되돌린다 ('커스텀' 라벨 불일치 방지).
      personaName: _personaText.text.trim().isEmpty
          ? kDefaultPersonaName
          : _personaName,
      personaText: _personaText.text.trim().isEmpty
          ? kPersonaPresets[kDefaultPersonaName]!
          : _personaText.text,
      harness: _harness.text, // 비우면 런타임에 기본 하네스 사용.
      confirmMode: _confirmMode,
    );
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final reasoning =
        _provider == Provider.openai && isOpenAiReasoningModel(_model.text);
    final personaItems = <String>[...kPersonaPresets.keys, _customPersona];

    return Scaffold(
      appBar: AppBar(
        title: const Text('설정'),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text('저장'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          // 공급자
          DropdownButtonFormField<Provider>(
            initialValue: _provider,
            decoration: const InputDecoration(
              labelText: '공급자',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final p in Provider.values)
                DropdownMenuItem(value: p, child: Text(kProviders[p]!.label)),
            ],
            onChanged: _onProviderChanged,
          ),
          const SizedBox(height: 16),

          // 모델명
          TextField(
            controller: _model,
            decoration: const InputDecoration(
              labelText: '모델명',
              helperText: '공급자를 바꾸면 기본 모델로 자동 설정됩니다.',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}), // reasoning 안내 갱신
          ),
          const SizedBox(height: 16),

          // API Key
          TextField(
            controller: _apiKey,
            obscureText: _obscure,
            decoration: InputDecoration(
              labelText: 'API Key',
              helperText: '기기 보안 영역(Android Keystore / iOS Keychain)에 저장됩니다.',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Temperature
          Row(
            children: [
              const Text('Temperature'),
              const Spacer(),
              Text(_temperature.toStringAsFixed(2)),
            ],
          ),
          Slider(
            value: _temperature.clamp(0, 1),
            min: 0,
            max: 1,
            divisions: 20,
            label: _temperature.toStringAsFixed(2),
            onChanged: (v) => setState(() => _temperature = v),
          ),
          if (reasoning)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text(
                '참고: reasoning 모델(gpt-5.x/o-시리즈)은 temperature를 무시하고 '
                'max_completion_tokens를 사용할 수 있습니다.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ),
          const SizedBox(height: 8),

          // Max tokens
          TextField(
            controller: _maxTokens,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(
              labelText: '최대 토큰 (공급자별 자동)',
              helperText: '공급자를 바꾸면 권장 최대값으로 자동 설정됩니다. 직접 조정 가능.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),

          // 변경 전 확인 토글
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('변경 전 확인 (plan 먼저)'),
            subtitle: const Text('켜면 항상 계획을 먼저 보여주고, 진행을 눌러야 적용됩니다.'),
            value: _confirmMode,
            onChanged: (v) => setState(() => _confirmMode = v),
          ),
          const Divider(height: 28),

          // 페르소나
          Text('디자인 페르소나', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: personaItems.contains(_personaName)
                ? _personaName
                : _customPersona,
            decoration: const InputDecoration(
              labelText: '프리셋',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final name in personaItems)
                DropdownMenuItem(value: name, child: Text(name)),
            ],
            onChanged: _onPersonaSelected,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _personaText,
            minLines: 3,
            maxLines: 8,
            onChanged: _onPersonaTextChanged,
            decoration: const InputDecoration(
              labelText: '페르소나 설명 (자유 편집)',
              helperText: '직접 손대면 "커스텀"으로 표시됩니다.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),

          // 고급: 하네스 편집
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              title: const Text('고급 — 하네스 편집'),
              subtitle: const Text('비우면 기본 하네스를 사용합니다.'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.download, size: 18),
                    label: const Text('기본 하네스 불러오기'),
                    onPressed: () =>
                        setState(() => _harness.text = kDefaultHarness),
                  ),
                ),
                TextField(
                  controller: _harness,
                  minLines: 6,
                  maxLines: 20,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  decoration: const InputDecoration(
                    hintText: '(비어 있음 → 기본 하네스 사용)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 액션
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _resetDefaultsKeepKey,
                  child: const Text('기본값 초기화\n(API Key 유지)',
                      textAlign: TextAlign.center),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('저장'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
