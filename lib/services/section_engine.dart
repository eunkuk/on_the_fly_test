// 섹션 엔진 — 순수 함수 모음(Flutter 비의존, 단위테스트 대상).
//
// 앵커 문법: <!-- @feature:ID --> …markup… <!-- @end:ID -->  (ID = [a-z0-9_]+)
// 책임: 레지스트리 파싱, 섹션 splice, 빌드 검증(잘림/구조 가드), CSP 주입, 편집 라우팅.
// 호스트는 모델 출력을 신뢰하지 않고 이 함수들로 검증·정규화한 뒤에만 적용한다.

import '../models/parsed_response.dart';

/// 호스트가 보장하는 CSP. img-src 에 data: 를 허용(이모지/아이콘 data-URI 차단 방지).
const String kCspMeta =
    r'''<meta http-equiv="Content-Security-Policy" content="default-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src 'self' data:; connect-src 'none'">''';

/// 런타임 오류 캡처 부트스트랩 — 호스트가 주입(모델 누락과 무관하게 보장).
/// OTFError 자바스크립트 채널로 최근 오류를 전달한다.
const String kErrorBootstrapJs = r'''<script>
(function(){
  function send(o){ try{ OTFError.postMessage(JSON.stringify(o)); }catch(e){} }
  window.addEventListener('error', function(e){
    send({ message:String((e&&e.message)||(e&&e.error)||'error'),
           src:String((e&&e.filename)||''), line:(e&&e.lineno)||0, col:(e&&e.colno)||0,
           stack:(e&&e.error&&e.error.stack)?String(e.error.stack):'' });
  });
  window.addEventListener('unhandledrejection', function(e){
    var r=e&&e.reason;
    send({ message:'unhandledrejection: '+String((r&&r.message)?r.message:r),
           stack:(r&&r.stack)?String(r.stack):'' });
  });
})();
</script>''';

final RegExp _openRe = RegExp(r'<!--\s*@feature:([a-z0-9_]+)\s*-->');
final RegExp _closeRe = RegExp(r'<!--\s*@end:([a-z0-9_]+)\s*-->');

class Section {
  final String id;
  final int start; // open 앵커 시작 인덱스
  final int end; // close 앵커 끝(직후) 인덱스
  final String block; // open~close 전체
  const Section(this.id, this.start, this.end, this.block);
}

class RegistryResult {
  final List<String> ids; // 문서 순서
  final Map<String, Section> sections;
  final bool ok;
  final String? error;
  const RegistryResult(this.ids, this.sections, this.ok, this.error);

  String get csv => ids.join(', ');
}

class _Ev {
  final int start;
  final int end;
  final String id;
  final bool open;
  const _Ev(this.start, this.end, this.id, this.open);
}

/// 전체 HTML 에서 섹션 앵커를 선형 스캔 — 중복/누락/불균형/중첩/stray 검출.
RegistryResult parseRegistry(String html) {
  final events = <_Ev>[
    for (final m in _openRe.allMatches(html))
      _Ev(m.start, m.end, m.group(1)!, true),
    for (final m in _closeRe.allMatches(html))
      _Ev(m.start, m.end, m.group(1)!, false),
  ]..sort((a, b) => a.start.compareTo(b.start));

  final ids = <String>[];
  final sections = <String, Section>{};
  String? openId;
  int openStart = 0;

  for (final e in events) {
    if (e.open) {
      if (openId != null) {
        return RegistryResult(ids, sections, false,
            '중첩/미종료 앵커: @feature:${e.id} (이전 @feature:$openId 미종료)');
      }
      if (sections.containsKey(e.id)) {
        return RegistryResult(ids, sections, false, '중복 섹션 id: ${e.id}');
      }
      openId = e.id;
      openStart = e.start;
    } else {
      if (openId == null) {
        return RegistryResult(ids, sections, false, '짝 없는 @end:${e.id}');
      }
      if (e.id != openId) {
        return RegistryResult(
            ids, sections, false, '앵커 불일치: @feature:$openId … @end:${e.id}');
      }
      sections[openId] =
          Section(openId, openStart, e.end, html.substring(openStart, e.end));
      ids.add(openId);
      openId = null;
    }
  }
  if (openId != null) {
    return RegistryResult(ids, sections, false, '닫히지 않은 섹션: @feature:$openId');
  }
  return RegistryResult(ids, sections, true, null);
}

class SpliceResult {
  final bool ok;
  final String? html;
  final String? error;
  const SpliceResult(this.ok, this.html, this.error);
}

/// 섹션 빌드 블록(앵커 포함)을 현재 전체 HTML 의 해당 섹션에 제자리 치환.
/// 나머지 바이트는 그대로 보존한다.
SpliceResult spliceSection(
    String currentFull, String returnedBlock, String target) {
  final reg = parseRegistry(currentFull);
  if (!reg.ok) {
    return SpliceResult(false, null, '현재 코드 앵커 손상: ${reg.error}');
  }
  final block = returnedBlock.trim();
  final lower = block.toLowerCase();
  if (lower.contains('<!doctype') || lower.contains('<html')) {
    return const SpliceResult(false, null, '섹션 응답에 전체 문서가 들어왔습니다.');
  }
  final blockReg = parseRegistry(block);
  if (!blockReg.ok || blockReg.ids.length != 1) {
    return SpliceResult(
        false, null, '섹션 블록 앵커가 올바르지 않습니다(${blockReg.error ?? '앵커 1쌍 아님'}).');
  }
  final blockId = blockReg.ids.first;
  if (blockId != target) {
    return SpliceResult(false, null, '블록 id($blockId)가 대상($target)과 다릅니다.');
  }
  final sec = reg.sections[target];
  if (sec == null) {
    return SpliceResult(
        false, null, '대상 섹션($target)이 현재 코드에 없습니다(신규 기능은 전체 빌드로).');
  }
  final newHtml =
      currentFull.substring(0, sec.start) + block + currentFull.substring(sec.end);
  return SpliceResult(true, newHtml, null);
}

class BuildResult {
  final bool ok;
  final String code; // 'ok' | 'no-end' | 'empty' | 'no-target' | 'full-start'
  // | 'full-truncated' | 'full-anchors' | 'section'
  final String message; // 한국어(스낵바용)
  final String html; // 적용할 전체 HTML(ok 일 때)
  const BuildResult({
    required this.ok,
    required this.code,
    required this.message,
    this.html = '',
  });
}

/// 빌드 검증 + 적용 결과(전체 HTML) 산출. side-effect 없음.
/// scope/target 은 **호스트가 요청한 값**(모델 응답이 아니라). 모델이 section 요청에
/// full 을 반환해도 spliceSection 이 거부하므로 다른 섹션 유실을 막는다.
/// currentHtml: 수정 대상의 현재 전체 HTML(신규 생성은 '').
BuildResult applyBuild({
  required ParsedResponse parsed,
  required String currentHtml,
  String scope = 'full',
  String target = '',
}) {
  if (!parsed.endSeen) {
    return const BuildResult(
        ok: false,
        code: 'no-end',
        message: '응답이 잘린 것 같습니다(완료 표시 누락). 적용하지 않았습니다.');
  }
  final html = parsed.html.trim();
  if (html.isEmpty) {
    return const BuildResult(
        ok: false, code: 'empty', message: '빌드 응답에 HTML이 없습니다.');
  }

  if (scope == 'section') {
    if (target.isEmpty) {
      return const BuildResult(
          ok: false, code: 'no-target', message: '섹션 편집인데 대상(TARGET)이 없습니다.');
    }
    final sp = spliceSection(currentHtml, html, target);
    if (!sp.ok) {
      return BuildResult(
          ok: false, code: 'section', message: sp.error ?? '섹션 적용에 실패했습니다.');
    }
    return BuildResult(ok: true, code: 'ok', message: '', html: sp.html!);
  }

  // scope == full
  final lower = html.toLowerCase();
  if (!lower.startsWith('<!doctype') && !lower.startsWith('<html')) {
    return const BuildResult(
        ok: false,
        code: 'full-start',
        message: '전체 문서가 <!DOCTYPE>로 시작하지 않습니다(잘림 가능).');
  }
  if (!lower.endsWith('</html>')) {
    return const BuildResult(
        ok: false,
        code: 'full-truncated',
        message: '전체 문서가 </html>로 끝나지 않습니다(응답 잘림).');
  }
  final reg = parseRegistry(html);
  if (!reg.ok) {
    return BuildResult(
        ok: false, code: 'full-anchors', message: '문서 앵커 구조 오류: ${reg.error}');
  }
  return BuildResult(ok: true, code: 'ok', message: '', html: html);
}

final RegExp _cspRe = RegExp(
  r'''<meta[^>]*http-equiv\s*=\s*["']content-security-policy["'][^>]*>''',
  caseSensitive: false,
);
final RegExp _headRe = RegExp(r'<head[^>]*>', caseSensitive: false);
final RegExp _htmlRe = RegExp(r'<html[^>]*>', caseSensitive: false);

/// 로드 전 호스트가 CSP meta 를 보장(없으면 삽입, 있으면 교체). 멱등.
String ensureCsp(String fullHtml) {
  if (_cspRe.hasMatch(fullHtml)) {
    return fullHtml.replaceFirst(_cspRe, kCspMeta);
  }
  final head = _headRe.firstMatch(fullHtml);
  if (head != null) {
    return '${fullHtml.substring(0, head.end)}\n$kCspMeta${fullHtml.substring(head.end)}';
  }
  final htmlTag = _htmlRe.firstMatch(fullHtml);
  if (htmlTag != null) {
    return '${fullHtml.substring(0, htmlTag.end)}\n<head>$kCspMeta</head>'
        '${fullHtml.substring(htmlTag.end)}';
  }
  return '$kCspMeta\n$fullHtml';
}

/// 로드 직전 CSP + 오류 부트스트랩을 함께 주입.
String injectHostScripts(String fullHtml) {
  final withCsp = ensureCsp(fullHtml);
  // 부트스트랩은 </body> 직전(없으면 끝)에 1회만.
  if (withCsp.contains('OTFError.postMessage')) return withCsp;
  final idx = withCsp.toLowerCase().lastIndexOf('</body>');
  if (idx >= 0) {
    return '${withCsp.substring(0, idx)}$kErrorBootstrapJs${withCsp.substring(idx)}';
  }
  return '$withCsp$kErrorBootstrapJs';
}

class EditRoute {
  final String scope; // 'full' | 'section'
  final String? target; // section id (scope=='section')
  const EditRoute(this.scope, this.target);
}

const List<String> _themeWords = [
  '테마', '다크', '다크모드', 'dark', '색', '컬러', 'color', '글꼴', '폰트', 'font', '배경색', '테마색',
];

/// 요청+레지스트리로 편집 타깃을 추정(칩 자동선택용). 불확실하면 full.
EditRoute routeEdit({required String request, required List<String> registry}) {
  if (registry.isEmpty) return const EditRoute('full', null);
  final r = request.toLowerCase();
  if (registry.contains('_theme') && _themeWords.any((w) => r.contains(w))) {
    return const EditRoute('section', '_theme');
  }
  for (final id in registry) {
    if (id.startsWith('_')) continue;
    if (r.contains(id)) return EditRoute('section', id);
  }
  return const EditRoute('full', null);
}
