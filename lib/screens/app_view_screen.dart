// 앱 전용 페이지 — 앱별 WebView(고유 origin) + 수정 명령 + 앱별 undo + 삭제.

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../constants.dart';
import '../models/feature_app.dart';
import '../models/parsed_response.dart';
import '../models/settings.dart';
import '../services/app_repository.dart';
import '../services/llm_client.dart';
import '../services/response_parser.dart';
import '../widgets/busy_overlay.dart';
import '../widgets/command_bar.dart';
import '../widgets/plan_banner.dart';
import 'wiki_screen.dart';

class AppViewScreen extends StatefulWidget {
  final FeatureApp app;
  final Settings settings;
  final AppRepository appRepo;

  const AppViewScreen({
    super.key,
    required this.app,
    required this.settings,
    required this.appRepo,
  });

  @override
  State<AppViewScreen> createState() => _AppViewScreenState();
}

class _AppViewScreenState extends State<AppViewScreen> {
  late final FeatureApp app = widget.app;
  Settings get settings => widget.settings;
  AppRepository get repo => widget.appRepo;

  late final WebViewController _web;
  final List<(String html, String wiki)> _undo = <(String, String)>[];

  bool _busy = false;
  bool _webLoading = false;
  String? _planMessage;
  String? _planRequest;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFFFFFFFF))
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (_) {
          if (mounted) setState(() => _webLoading = true);
        },
        onPageFinished: (_) {
          if (mounted) setState(() => _webLoading = false);
        },
      ));
    _load();
  }

  void _load() {
    // 앱별 고유 origin → localStorage 격리·영속.
    _web.loadHtmlString(
      app.html.trim().isEmpty ? kSeedAppHtml : app.html,
      baseUrl: originFor(app.id),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));
  }

  String _content(String request, bool confirmed) {
    final sb = StringBuffer();
    sb.writeln('=== Mode: EDIT APP ===');
    sb.writeln('=== Confirm mode: ${settings.confirmMode ? 'ON' : 'OFF'} ===');
    sb.writeln('=== App Name ===');
    sb.writeln(app.name);
    sb.writeln('=== Project Wiki ===');
    sb.writeln(app.wiki.trim().isEmpty ? '(empty)' : app.wiki.trim());
    sb.writeln('=== Current Code ===');
    sb.writeln(app.html);
    sb.writeln('=== End Current Code ===');
    sb.write('User request: $request');
    if (confirmed) sb.write('\n\nUser confirms the plan. Proceed to build.');
    return sb.toString();
  }

  Future<void> _send({required String request, bool confirmed = false}) async {
    request = request.trim();
    if (request.isEmpty) return;
    if (settings.apiKey.trim().isEmpty) {
      _snack('먼저 홈 화면 설정에서 API Key를 입력하세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final raw = await callLlm(settings, settings.systemPrompt, _content(request, confirmed));
      final parsed = parseResponse(raw);
      final showPlanFirst = !confirmed &&
          (settings.confirmMode || parsed.type == ResponseType.plan);

      if (showPlanFirst) {
        if (!mounted) return;
        setState(() {
          _planMessage = parsed.message.trim().isNotEmpty
              ? parsed.message.trim()
              : '이 변경을 진행할까요?';
          _planRequest = request;
        });
      } else {
        if (parsed.html.trim().isEmpty) {
          _snack('수정 응답에 HTML이 없습니다. 다시 시도해 주세요.');
          return;
        }
        _undo.add((app.html, app.wiki));
        app.html = parsed.html;
        if (parsed.wiki.trim().isNotEmpty) app.wiki = parsed.wiki.trim();
        // 이름/아이콘은 모델이 명시할 때만 갱신(편집에서는 선택).
        if (parsed.name.trim().isNotEmpty) app.name = parsed.name.trim();
        if (parsed.icon.trim().isNotEmpty) app.icon = parsed.icon.trim();
        await repo.update(app);
        _load();
        if (!mounted) return;
        setState(() {
          _planMessage = null;
          _planRequest = null;
        });
        _snack(parsed.message.trim().isNotEmpty
            ? parsed.message.trim()
            : '변경을 적용했습니다.');
      }
    } catch (e) {
      _snack('오류: '
          '${e is Exception ? e.toString().replaceFirst('Exception: ', '') : e}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _undoLast() async {
    if (_undo.isEmpty) {
      _snack('되돌릴 변경이 없습니다.');
      return;
    }
    final prev = _undo.removeLast();
    app.html = prev.$1;
    app.wiki = prev.$2;
    await repo.update(app);
    _load();
    _snack('직전 상태로 되돌렸습니다.');
    setState(() {});
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('"${app.name}" 삭제'),
        content: const Text('이 앱과 데이터를 삭제합니다.\n(WebView 내부 localStorage 는 남을 수 있습니다.)\n계속할까요?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('삭제')),
        ],
      ),
    );
    if (ok != true) return;
    await repo.delete(app.id);
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _openWiki() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => WikiScreen(wiki: app.wiki, title: '${app.name} 위키')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(app.name),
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
            tooltip: '앱 삭제',
            onPressed: _delete,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  WebViewWidget(controller: _web),
                  BusyOverlay(show: _webLoading || _busy, label: _busy ? '생성 중…' : null),
                ],
              ),
            ),
            if (_planMessage != null)
              PlanBanner(
                message: _planMessage!,
                busy: _busy,
                onCancel: () {
                  setState(() {
                    _planMessage = null;
                    _planRequest = null;
                  });
                  _snack('계획을 취소했습니다.');
                },
                onProceed: () {
                  final r = _planRequest;
                  if (r != null) _send(request: r, confirmed: true);
                },
              ),
            CommandBar(
              busy: _busy,
              hintText: '이 앱 수정 — 예: 다크모드 추가',
              onSubmit: (t) => _send(request: t),
              onMic: () => _snack('음성 입력(STT)은 다음 단계에서 지원됩니다.'),
            ),
          ],
        ),
      ),
    );
  }
}
