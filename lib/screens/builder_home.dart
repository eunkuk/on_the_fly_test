// 메인 화면 (임시) — 단일 WebView 핫 리로드. 커밋 4에서 홈 그리드로 대체 예정.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../constants.dart';
import '../models/parsed_response.dart';
import '../models/settings.dart';
import '../services/llm_client.dart';
import '../services/response_parser.dart';
import '../services/settings_repository.dart';
import 'settings_screen.dart';
import 'wiki_screen.dart';

class BuilderHome extends StatefulWidget {
  final SharedPreferences prefs;
  final SettingsRepository settingsRepo;
  final Settings settings;
  final String initialHtml;
  final String initialWiki;

  const BuilderHome({
    super.key,
    required this.prefs,
    required this.settingsRepo,
    required this.settings,
    required this.initialHtml,
    required this.initialWiki,
  });

  @override
  State<BuilderHome> createState() => _BuilderHomeState();
}

class _BuilderHomeState extends State<BuilderHome> {
  late final SharedPreferences prefs = widget.prefs;
  late Settings settings = widget.settings;
  late String currentHtml = widget.initialHtml;
  late String wiki = widget.initialWiki;

  // (html, wiki) 쌍을 함께 보관 — undo 시 둘 다 복원해 영속 상태가 어긋나지 않게 한다.
  final List<(String html, String wiki)> _undo = <(String, String)>[];
  final TextEditingController _cmd = TextEditingController();

  late final WebViewController _web;

  bool _busy = false; // LLM 호출 진행 중
  bool _webLoading = false; // WebView 페이지 로딩 중
  String? _planMessage; // 대기 중인 plan 메시지
  String? _planRequest; // plan 승인 시 다시 보낼 원본 명령

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted) // 필수
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _webLoading = true);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _webLoading = false);
        },
      ));
    // 안드로이드 WebView 의 DOM storage(localStorage)는 기본 활성화되어 있다.
    // baseUrl 을 고정 origin 으로 주어야만 localStorage 가 동작/영속한다.
    _loadHtml(currentHtml);
  }

  @override
  void dispose() {
    _cmd.dispose();
    super.dispose();
  }

  void _loadHtml(String html) {
    // 고정 baseUrl → origin = https://localhost → localStorage 영속.
    _web.loadHtmlString(html, baseUrl: kBaseUrl);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 4),
      ));
  }

  String _buildUserContent(String request, bool confirmed) {
    final sb = StringBuffer();
    sb.writeln('=== Confirm mode: ${settings.confirmMode ? 'ON' : 'OFF'} ===');
    sb.writeln('=== Project Wiki ===');
    sb.writeln(wiki.trim().isEmpty ? '(empty)' : wiki.trim());
    sb.writeln('=== Current Code ===');
    sb.writeln(currentHtml);
    sb.writeln('=== End Current Code ===');
    sb.write('User request: $request');
    if (confirmed) {
      sb.write('\n\nUser confirms the plan. Proceed to build.');
    }
    return sb.toString();
  }

  Future<void> _send({required String request, bool confirmed = false}) async {
    request = request.trim();
    if (request.isEmpty) return;
    if (settings.apiKey.trim().isEmpty) {
      _snack('먼저 설정에서 API Key를 입력하세요.');
      _openSettings();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final content = _buildUserContent(request, confirmed);
      final raw = await callLlm(settings, settings.systemPrompt, content);
      final parsed = parseResponse(raw);

      // 변경 전 확인(plan 먼저)은 모델이 무시할 수 있으므로 Dart 측에서도 강제한다:
      // confirmMode 가 켜져 있고 아직 승인 전이면, 모델이 build 를 줘도 plan 으로 다룬다.
      final showPlanFirst = !confirmed &&
          (settings.confirmMode || parsed.type == ResponseType.plan);

      if (showPlanFirst) {
        // 계획 제시 → 사용자 확인 대기. HTML 적용하지 않음.
        if (!mounted) return;
        setState(() {
          _planMessage = parsed.message.trim().isNotEmpty
              ? parsed.message.trim()
              : '이 변경을 진행할까요?';
          _planRequest = request;
        });
        _cmd.clear();
      } else {
        // build (또는 사용자가 승인한 plan).
        if (parsed.html.trim().isEmpty) {
          // 승인했는데 또 HTML 없는 응답이 온 경우: 계획/요청 상태를 유지해
          // (배너가 있으면) '진행'으로 다시 시도할 수 있게 둔다.
          _snack('빌드 응답에 HTML이 없습니다. 다시 시도해 주세요.');
          return; // try 안 — finally 에서 _busy 해제됨.
        }
        await _applyBuild(parsed);
        _snack(parsed.message.trim().isNotEmpty
            ? parsed.message.trim()
            : '변경을 적용했습니다.');
        if (!mounted) return;
        setState(() {
          _planMessage = null;
          _planRequest = null;
        });
        _cmd.clear();
      }
    } catch (e) {
      _snack('오류: '
          '${e is Exception ? e.toString().replaceFirst('Exception: ', '') : e}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyBuild(ParsedResponse p) async {
    _undo.add((currentHtml, wiki)); // 직전 (HTML, 위키) 를 undo 스택에 push.
    currentHtml = p.html;
    if (p.wiki.trim().isNotEmpty) wiki = p.wiki.trim();
    await prefs.setString(kKeyHtml, currentHtml);
    await prefs.setString(kKeyWiki, wiki);
    _loadHtml(currentHtml); // 핫 리로드 (origin 동일 → localStorage 유지).
    if (mounted) setState(() {});
  }

  void _undoLast() {
    if (_undo.isEmpty) {
      _snack('되돌릴 변경이 없습니다.');
      return;
    }
    final prev = _undo.removeLast();
    currentHtml = prev.$1;
    wiki = prev.$2;
    prefs.setString(kKeyHtml, currentHtml);
    prefs.setString(kKeyWiki, wiki);
    _loadHtml(currentHtml);
    _snack('직전 상태로 되돌렸습니다.');
    setState(() {});
  }

  Future<void> _resetApp() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('앱 초기화'),
        content: const Text('생성된 모든 기능과 위키가 씨앗 상태로 초기화됩니다.\n'
            '(WebView 내부 localStorage 데이터는 남을 수 있습니다.)\n계속할까요?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('초기화')),
        ],
      ),
    );
    if (ok != true) return;
    _undo.clear();
    currentHtml = kSeedHtml;
    wiki = '';
    await prefs.remove(kKeyHtml);
    await prefs.remove(kKeyWiki);
    _loadHtml(currentHtml);
    if (!mounted) return;
    setState(() {
      _planMessage = null;
      _planRequest = null;
    });
    _snack('앱을 초기 상태로 되돌렸습니다.');
  }

  Future<void> _openWiki() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => WikiScreen(wiki: wiki)),
    );
  }

  Future<void> _openSettings() async {
    final result = await Navigator.push<Settings>(
      context,
      MaterialPageRoute(
          builder: (_) => SettingsScreen(initial: settings.copy())),
    );
    if (result == null) return;
    await widget.settingsRepo.save(result); // 키는 시큐어, 나머지는 prefs
    if (!mounted) return;
    setState(() => settings = result);
    _snack('설정을 저장했습니다.');
  }

  @override
  Widget build(BuildContext context) {
    final info = kProviders[settings.provider]!;
    final hasKey = settings.apiKey.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('온더플라이 앱 빌더'),
        actions: [
          IconButton(
            tooltip: '되돌리기',
            onPressed: _undo.isEmpty ? null : _undoLast,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: '위키 보기',
            onPressed: _openWiki,
            icon: const Icon(Icons.menu_book_outlined),
          ),
          IconButton(
            tooltip: '설정',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          IconButton(
            tooltip: '앱 초기화',
            onPressed: _resetApp,
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            _statusStrip(info, hasKey),
            Expanded(
              child: Stack(
                children: [
                  WebViewWidget(controller: _web),
                  if (_webLoading || _busy)
                    Positioned.fill(
                      child: ColoredBox(
                        color: Colors.white.withValues(alpha: 0.55),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              if (_busy) ...const [
                                SizedBox(height: 12),
                                Text('생성 중…'),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_planMessage != null) _planBanner(),
            _inputBar(hasKey),
          ],
        ),
      ),
    );
  }

  Widget _statusStrip(ProviderInfo info, bool hasKey) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: InkWell(
        onTap: _openSettings,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.bolt, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${info.label} · ${settings.model} · ${settings.personaName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              if (!hasKey) ...const [
                Icon(Icons.warning_amber_rounded,
                    size: 16, color: Color(0xFFB26A00)),
                SizedBox(width: 4),
                Text('API Key 없음',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB26A00))),
              ] else
                const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  Widget _planBanner() {
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.lightbulb_outline, size: 18),
                SizedBox(width: 6),
                Text('계획 제안', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(
                child: Text(_planMessage ?? ''),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () {
                          setState(() {
                            _planMessage = null;
                            _planRequest = null;
                          });
                          _snack('계획을 취소했습니다.');
                        },
                  child: const Text('취소'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final r = _planRequest;
                          if (r != null) {
                            _send(request: r, confirmed: true);
                          }
                        },
                  child: const Text('진행'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _inputBar(bool hasKey) {
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: '음성 입력 (STT)',
                onPressed: () => _snack('음성 입력(STT)은 다음 단계에서 지원됩니다.'),
                icon: const Icon(Icons.mic_none),
              ),
              Expanded(
                child: TextField(
                  controller: _cmd,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  enabled: !_busy,
                  onSubmitted: (v) => _send(request: v),
                  decoration: InputDecoration(
                    hintText: hasKey
                        ? '예: 메모장 만들어줘 / 캘린더 추가해줘'
                        : '설정에서 API Key를 먼저 입력하세요',
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: '전송',
                onPressed: _busy ? null : () => _send(request: _cmd.text),
                icon: _busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
