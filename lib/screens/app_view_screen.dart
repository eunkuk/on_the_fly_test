// 앱 전용 페이지 — 앱별 WebView(고유 origin) + 수정 명령 + 앱별 undo + 삭제.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../constants.dart';
import '../models/feature_app.dart';
import '../models/parsed_response.dart';
import '../models/settings.dart';
import '../services/app_repository.dart';
import '../services/llm_client.dart';
import '../services/response_parser.dart';
import '../services/section_engine.dart';
import '../widgets/busy_overlay.dart';
import '../widgets/command_bar.dart';
import '../widgets/plan_banner.dart';
import '../widgets/target_chips.dart';
import 'version_history_screen.dart';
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

  bool _busy = false;
  bool _webLoading = false;
  String? _planMessage;
  String? _planRequest;
  String _editSel = 'auto'; // 칩 선택: 'auto'(추천) | 'full' | <section id>
  String? _lastError; // 최근 런타임 오류(인메모리, 수동 자가수정용)

  /// 호출 전 편집 타깃 결정(호스트 권한). 'auto'면 routeEdit 추천.
  ({String scope, String? target}) _resolveEdit(String request) {
    final reg = parseRegistry(app.html);
    if (!reg.ok || reg.ids.isEmpty) return (scope: 'full', target: null);
    if (_editSel == 'auto') {
      final r = routeEdit(request: request, registry: reg.ids);
      return (scope: r.scope, target: r.target);
    }
    if (_editSel != 'full' && reg.sections.containsKey(_editSel)) {
      return (scope: 'section', target: _editSel);
    }
    return (scope: 'full', target: null);
  }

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
    // 오류 캡처 채널 등록 후 로드(주입된 부트스트랩이 OTFError 로 post).
    _web.addJavaScriptChannel('OTFError', onMessageReceived: _onRuntimeError);
    _load();
  }

  void _onRuntimeError(JavaScriptMessage m) {
    String text;
    try {
      final j = jsonDecode(m.message);
      if (j is Map) {
        final msg = (j['message'] ?? '').toString();
        final src = (j['src'] ?? '').toString();
        final line = (j['line'] ?? '').toString();
        final stack = (j['stack'] ?? '').toString();
        text = msg +
            (src.isNotEmpty ? '\n@ $src:$line' : '') +
            (stack.isNotEmpty ? '\n$stack' : '');
      } else {
        text = m.message;
      }
    } catch (_) {
      text = m.message; // 비 JSON 페이로드도 그대로 보관
    }
    text = text.trim();
    if (text.isEmpty) return;
    if (text.length > 4000) text = text.substring(0, 4000);
    if (!mounted) {
      _lastError = text;
      return;
    }
    setState(() => _lastError = text);
  }

  void _fixError() {
    final err = _lastError;
    if (err == null) return;
    _send(request: '위 런타임 오류를 진단하고 최소한으로 고쳐줘.', runtimeError: err);
  }

  void _load() {
    // 앱별 고유 origin → localStorage 격리·영속. CSP 는 호스트가 로드 시 주입(모델 무관).
    _web.loadHtmlString(
      // CSP + 오류 캡처 부트스트랩을 호스트가 주입(모델 신뢰 안 함).
      injectHostScripts(app.html.trim().isEmpty ? kSeedAppHtml : app.html),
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

  String _content(
    String request,
    bool confirmed, {
    String? answer,
    String scope = 'full',
    String? target,
    String? runtimeError,
  }) {
    final reg = parseRegistry(app.html);
    final isSection =
        scope == 'section' && target != null && reg.sections.containsKey(target);
    final sb = StringBuffer();
    sb.writeln('=== Confirm mode: ${settings.confirmMode ? 'ON' : 'OFF'} ===');
    sb.writeln('=== App Name ===');
    sb.writeln(app.name);
    sb.writeln('=== Project Wiki ===');
    sb.writeln(app.wiki.trim().isEmpty ? '(empty)' : app.wiki.trim());
    sb.writeln('=== Section registry ===');
    sb.writeln(reg.ok && reg.ids.isNotEmpty
        ? reg.csv
        : '(none — 비앵커/레거시 앱; 전체 빌드로 앵커 구조(_shell/_theme/기능들)를 만들 것)');
    sb.writeln('=== Edit target ===');
    sb.writeln(isSection ? 'section:$target' : 'full');
    sb.writeln('=== Current Code ===');
    sb.writeln(isSection ? reg.sections[target]!.block : app.html);
    sb.writeln('=== End Current Code ===');
    if (runtimeError != null && runtimeError.trim().isNotEmpty) {
      sb.writeln('=== Runtime Error ===');
      sb.writeln(runtimeError.trim());
    }
    sb.write('User request: $request');
    if (answer != null && answer.trim().isNotEmpty) {
      sb.write('\n\n=== 직전에 네가 제안한 계획 ===\n${_planMessage ?? ''}'
          '\n=== 그 계획에 대한 사용자 답변 ===\n${answer.trim()}'
          '\n(위 답변을 반영해 진행해줘.)');
    }
    if (confirmed) sb.write('\n\nUser confirms the plan. Proceed to build.');
    return sb.toString();
  }

  Future<void> _send({
    required String request,
    bool confirmed = false,
    String? answer,
    String? runtimeError,
  }) async {
    request = request.trim();
    if (request.isEmpty) return;
    if (settings.apiKey.trim().isEmpty) {
      _snack('먼저 홈 화면 설정에서 API Key를 입력하세요.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    final edit = _resolveEdit(request);
    try {
      final raw = await callLlm(
          settings,
          settings.systemPrompt,
          _content(request, confirmed,
              answer: answer,
              scope: edit.scope,
              target: edit.target,
              runtimeError: runtimeError));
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
        // 호스트 가드: 잘림/구조 검증 통과 후에만 적용(실패 시 상태 보존).
        final result = applyBuild(
            parsed: parsed,
            currentHtml: app.html,
            scope: edit.scope,
            target: edit.target ?? '');
        if (!result.ok) {
          _snack(result.message);
          return;
        }
        app.pushVersion(app.snapshot()); // 검증 통과 후 push → 직전 = last-known-good
        app.html = result.html;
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
          _lastError = null; // 수정 적용 — 오류 해소로 간주(재발 시 다시 캡처됨)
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
    if (app.history.isEmpty) {
      _snack('되돌릴 이전 버전이 없습니다.');
      return;
    }
    // 직전 버전을 소비해 한 단계 되돌린다(영속·다단계).
    final v = app.history.removeAt(0);
    app.html = v.html;
    app.wiki = v.wiki;
    app.name = v.name;
    app.icon = v.icon;
    await repo.update(app);
    _load();
    if (!mounted) return;
    _snack('직전 변경을 되돌렸습니다.');
    setState(() {});
  }

  void _answerPlan(String answer) {
    final req = _planRequest;
    if (req == null) return;
    _send(request: req, answer: answer); // 답변 반영해 다시 요청(또 plan 이면 재답변 가능)
  }

  Future<void> _openVersions() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => VersionHistoryScreen(app: app, onRestore: _restore),
      ),
    );
    if (mounted) setState(() {}); // 히스토리 변동(되돌리기 버튼 상태 등) 반영
  }

  Future<void> _restore(AppVersion v) async {
    app.pushVersion(app.snapshot()); // 현재 상태도 보존(비파괴 복원)
    app.html = v.html;
    app.wiki = v.wiki;
    app.name = v.name;
    app.icon = v.icon;
    await repo.update(app);
    _load();
    if (!mounted) return;
    _snack('선택한 버전으로 복원했습니다.');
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

  // 네이티브 데이터 초기화 — 이 앱의 샌드박스(localStorage)만 비운다.
  // 사용자가 "초기화"를 LLM 명령으로 입력하면 오해되므로 호스트가 직접 처리한다.
  Future<void> _resetData() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('데이터 초기화'),
        content: const Text('이 앱의 저장 데이터(localStorage)를 모두 비웁니다.\n'
            '코드는 그대로 유지됩니다. 계속할까요?'),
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
    try {
      await _web.runJavaScript(
          'try{localStorage.clear();sessionStorage.clear();}catch(e){}');
    } catch (_) {
      // 무시 — 재로드로 사용자에게 결과 반영.
    }
    _load(); // 재로드로 빈 상태 반영
    if (!mounted) return;
    _snack('이 앱의 데이터를 초기화했습니다.');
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
            onPressed: app.history.isEmpty ? null : _undoLast,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: '버전 기록',
            onPressed: _openVersions,
            icon: const Icon(Icons.history),
          ),
          PopupMenuButton<String>(
            tooltip: '더보기',
            onSelected: (v) {
              if (v == 'fix') _fixError();
              if (v == 'wiki') _openWiki();
              if (v == 'reset') _resetData();
              if (v == 'delete') _delete();
            },
            itemBuilder: (_) => [
              if (_lastError != null)
                const PopupMenuItem(
                  value: 'fix',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.healing_outlined),
                    title: Text('오류 고치기'),
                  ),
                ),
              const PopupMenuItem(
                value: 'wiki',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.menu_book_outlined),
                  title: Text('위키 보기'),
                ),
              ),
              PopupMenuItem(
                value: 'reset',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.cleaning_services_outlined),
                  title: Text('데이터 초기화'),
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.delete_outline),
                  title: Text('앱 삭제'),
                ),
              ),
            ],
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
                onAnswer: _answerPlan,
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
            Builder(builder: (context) {
              final reg = parseRegistry(app.html);
              if (!reg.ok || reg.ids.isEmpty) return const SizedBox.shrink();
              return TargetChips(
                ids: reg.ids,
                selected: _editSel,
                onSelected: (v) => setState(() => _editSel = v),
              );
            }),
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
