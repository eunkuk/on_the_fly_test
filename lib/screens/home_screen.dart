// 홈 — 앱 아이콘 바둑판(런처). 명령 = 새 앱 생성. 타일 탭 = 앱 페이지로 이동.

import 'package:flutter/material.dart';

import '../models/feature_app.dart';
import '../models/parsed_response.dart';
import '../models/settings.dart';
import '../services/app_repository.dart';
import '../services/llm_client.dart';
import '../services/response_parser.dart';
import '../services/section_engine.dart';
import '../services/settings_repository.dart';
import '../widgets/app_tile.dart';
import '../widgets/busy_overlay.dart';
import '../widgets/command_bar.dart';
import '../widgets/plan_banner.dart';
import 'app_view_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppRepository appRepo;
  final SettingsRepository settingsRepo;
  final Settings settings;

  const HomeScreen({
    super.key,
    required this.appRepo,
    required this.settingsRepo,
    required this.settings,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Settings settings = widget.settings;
  AppRepository get repo => widget.appRepo;

  bool _busy = false;
  String? _planMessage;
  String? _planRequest;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));
  }

  String _content(String request, bool confirmed, {String? answer}) {
    final sb = StringBuffer();
    sb.writeln('=== Confirm mode: ${settings.confirmMode ? 'ON' : 'OFF'} ===');
    sb.writeln('=== Project Wiki ===');
    sb.writeln('(empty — brand new app)');
    sb.writeln('=== Section registry ===');
    sb.writeln('(none — new app)');
    sb.writeln('=== Edit target ===');
    sb.writeln('full');
    sb.writeln('=== Current Code ===');
    sb.writeln('(none — creating a brand new standalone app)');
    sb.writeln('=== End Current Code ===');
    sb.write('User request: $request');
    if (answer != null && answer.trim().isNotEmpty) {
      sb.write('\n\n=== 직전에 네가 제안한 계획 ===\n${_planMessage ?? ''}'
          '\n=== 그 계획에 대한 사용자 답변 ===\n${answer.trim()}'
          '\n(위 답변을 반영해 진행해줘.)');
    }
    if (confirmed) sb.write('\n\nUser confirms the plan. Proceed to build.');
    return sb.toString();
  }

  String _deriveName(String request) {
    final t = request.trim();
    if (t.isEmpty) return '새 앱';
    return t.length <= 14 ? t : '${t.substring(0, 14)}…';
  }

  Future<void> _create({
    required String request,
    bool confirmed = false,
    String? answer,
  }) async {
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
      final raw = await callLlm(
          settings, settings.systemPrompt, _content(request, confirmed, answer: answer));
      final parsed = parseResponse(raw);
      final showPlanFirst = !confirmed &&
          (settings.confirmMode || parsed.type == ResponseType.plan);

      if (showPlanFirst) {
        if (!mounted) return;
        setState(() {
          _planMessage = parsed.message.trim().isNotEmpty
              ? parsed.message.trim()
              : '이 앱을 만들까요?';
          _planRequest = request;
        });
      } else {
        // 신규 앱은 항상 full — 잘림/구조 검증 통과 후에만 생성.
        final result = applyBuild(parsed: parsed, currentHtml: '');
        if (!result.ok) {
          _snack(result.message);
          return;
        }
        await repo.create(
          name: parsed.name.trim().isNotEmpty
              ? parsed.name.trim()
              : _deriveName(request),
          icon: parsed.icon.trim().isNotEmpty ? parsed.icon.trim() : '🧩',
          html: result.html,
          wiki: parsed.wiki,
        );
        if (!mounted) return;
        setState(() {
          _planMessage = null;
          _planRequest = null;
        });
        _snack(parsed.message.trim().isNotEmpty
            ? parsed.message.trim()
            : '새 앱을 만들었습니다.');
      }
    } catch (e) {
      _snack('오류: '
          '${e is Exception ? e.toString().replaceFirst('Exception: ', '') : e}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _answerPlan(String answer) {
    final req = _planRequest;
    if (req == null) return;
    _create(request: req, answer: answer); // 답변 반영해 다시 요청
  }

  Future<void> _open(AppMeta meta) async {
    FeatureApp app;
    try {
      app = await repo.load(meta.id);
    } catch (e) {
      _snack('앱을 열 수 없습니다: $e');
      return;
    }
    if (!mounted) return;
    await Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, _, _) =>
            AppViewScreen(app: app, settings: settings, appRepo: repo),
        transitionsBuilder: (_, anim, _, child) {
          final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.98, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
    if (mounted) setState(() {}); // 수정/삭제 반영을 위해 그리드 새로고침
  }

  Future<void> _openSettings() async {
    final result = await Navigator.push<Settings>(
      context,
      MaterialPageRoute(builder: (_) => SettingsScreen(initial: settings.copy())),
    );
    if (result == null) return;
    await widget.settingsRepo.save(result);
    if (!mounted) return;
    setState(() => settings = result);
    _snack('설정을 저장했습니다.');
  }

  Future<void> _tileMenu(AppMeta meta) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.drive_file_rename_outline),
              title: const Text('이름 변경'),
              onTap: () => Navigator.pop(ctx, 'rename'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('삭제'),
              onTap: () => Navigator.pop(ctx, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == 'rename') {
      await _rename(meta);
    } else if (action == 'delete') {
      await _deleteWithUndo(meta);
    }
  }

  Future<void> _rename(AppMeta meta) async {
    final controller = TextEditingController(text: meta.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('이름 변경'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('저장')),
        ],
      ),
    );
    controller.dispose();
    if (newName == null || newName.isEmpty) return;
    final app = await repo.load(meta.id);
    app.name = newName;
    await repo.update(app);
    if (mounted) setState(() {});
  }

  // 즉시 삭제 + "실행취소" 스낵바(원위치 복원). 확인 다이얼로그보다 매끄럽고 안전.
  Future<void> _deleteWithUndo(AppMeta meta) async {
    final idx = repo.apps.indexWhere((m) => m.id == meta.id);
    FeatureApp app;
    try {
      app = await repo.load(meta.id);
    } catch (e) {
      _snack('삭제할 앱을 읽을 수 없습니다: $e');
      return;
    }
    await repo.delete(meta.id);
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text("'${meta.name}' 삭제됨"),
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: '실행취소',
          onPressed: () async {
            await repo.restore(app, at: idx < 0 ? null : idx);
            if (mounted) setState(() {});
          },
        ),
      ));
  }

  // origin 격리 시연/검증용 예시 앱 — 둘 다 같은 localStorage 키('demo.counter')를
  // 쓰지만 앱별 origin 이 다르므로 값이 섞이지 않아야 한다.
  Future<void> _addExamples() async {
    await repo.create(
        name: '예시: 카운터 A',
        icon: '🔢',
        html: _demoCounterHtml('A'),
        wiki: '');
    await repo.create(
        name: '예시: 카운터 B',
        icon: '🔢',
        html: _demoCounterHtml('B'),
        wiki: '');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final apps = repo.apps;
    final hasKey = settings.apiKey.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('내 앱'),
        actions: [
          if (!hasKey)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Center(
                child: Text('API Key 없음',
                    style: TextStyle(fontSize: 12, color: Color(0xFFB26A00))),
              ),
            ),
          IconButton(
            tooltip: '설정',
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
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
                  apps.isEmpty ? _emptyState(hasKey) : _grid(apps),
                  BusyOverlay(show: _busy, label: '생성 중…'),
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
                  if (r != null) _create(request: r, confirmed: true);
                },
              ),
            CommandBar(
              busy: _busy,
              hintText: hasKey
                  ? '새 앱 만들기 — 예: 메모장 만들어줘'
                  : '설정에서 API Key를 먼저 입력하세요',
              onSubmit: (t) => _create(request: t),
              onMic: () => _snack('음성 입력(STT)은 다음 단계에서 지원됩니다.'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _grid(List<AppMeta> apps) {
    return LayoutBuilder(
      builder: (context, c) {
        final cross = (c.maxWidth / 110).floor().clamp(3, 6);
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cross,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.85,
          ),
          itemCount: apps.length,
          itemBuilder: (_, i) => AppTile(
            meta: apps[i],
            onTap: () => _open(apps[i]),
            onLongPress: () => _tileMenu(apps[i]),
          ),
        );
      },
    );
  }

  Widget _emptyState(bool hasKey) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.grid_view_rounded, size: 56, color: Colors.grey),
            const SizedBox(height: 16),
            Text('아직 앱이 없습니다',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text(
              '아래에 "메모장 만들어줘"처럼 입력하면\nAI가 새 앱을 만들어 여기 바둑판에 추가합니다.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            if (!hasKey)
              FilledButton.icon(
                onPressed: _openSettings,
                icon: const Icon(Icons.key),
                label: const Text('API Key 설정'),
              ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _addExamples,
              icon: const Icon(Icons.science_outlined),
              label: const Text('예시 앱 추가 (키 없이 둘러보기)'),
            ),
          ],
        ),
      ),
    );
  }

  String _demoCounterHtml(String tag) => '''<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>카운터 $tag</title>
<style>
  body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,"Noto Sans KR",sans-serif;
    margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;
    gap:8px;background:#f7f7f8;color:#1c1c1e;padding:env(safe-area-inset-top) 20px env(safe-area-inset-bottom)}
  h1{font-size:18px;margin:0}
  .n{font-size:72px;font-weight:800;margin:4px 0}
  button{font-size:18px;padding:14px 26px;border:0;border-radius:16px;background:#3d5afe;color:#fff;min-height:48px}
  .t{color:#8e8e93;font-size:13px;text-align:center;max-width:320px;margin-top:14px}
</style></head>
<body>
  <h1>예시 카운터 ($tag)</h1>
  <div class="n" id="n">0</div>
  <button id="b">+1 증가</button>
  <p class="t">값은 localStorage('demo.counter')에 저장됩니다. 카운터 A와 B의 값이 서로 섞이지 않으면 origin 격리가 정상입니다.</p>
  <script>
    var k='demo.counter';
    function read(){return parseInt(localStorage.getItem(k)||'0',10);}
    function render(){document.getElementById('n').textContent=read();}
    document.getElementById('b').onclick=function(){localStorage.setItem(k,String(read()+1));render();};
    render();
  </script>
</body></html>''';
}
