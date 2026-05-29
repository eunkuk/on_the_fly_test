// section_engine 순수 함수 단위테스트 — 호스트 가드의 핵심 안전망.

import 'package:flutter_test/flutter_test.dart';

import 'package:onthefly/models/parsed_response.dart';
import 'package:onthefly/services/section_engine.dart';

const String sampleFull = '''<!DOCTYPE html><html><head><title>t</title></head><body>
<!-- @feature:_theme -->:root{--c:#fff}<!-- @end:_theme -->
<!-- @feature:_shell --><nav>nav</nav><!-- @end:_shell -->
<!-- @feature:memo --><div id="memo-root">OLD</div><!-- @end:memo -->
<!-- @feature:calendar --><div id="calendar-root">cal</div><!-- @end:calendar -->
</body></html>''';

ParsedResponse _mk({
  String scope = 'full',
  String target = '',
  String html = '',
  bool end = true,
}) =>
    ParsedResponse(
      type: ResponseType.build,
      message: '',
      wiki: '',
      html: html,
      scope: scope,
      target: target,
      endSeen: end,
    );

void main() {
  group('parseRegistry', () {
    test('정상 — 문서 순서 ids + csv', () {
      final r = parseRegistry(sampleFull);
      expect(r.ok, isTrue);
      expect(r.ids, ['_theme', '_shell', 'memo', 'calendar']);
      expect(r.csv, '_theme, _shell, memo, calendar');
    });
    test('앵커 없음 → ok, 빈 목록', () {
      final r = parseRegistry('<html><body>x</body></html>');
      expect(r.ok, isTrue);
      expect(r.ids, isEmpty);
    });
    test('중복 id → 실패', () {
      final r = parseRegistry(
          '<!-- @feature:memo -->a<!-- @end:memo --><!-- @feature:memo -->b<!-- @end:memo -->');
      expect(r.ok, isFalse);
    });
    test('닫히지 않음 → 실패', () {
      expect(parseRegistry('<!-- @feature:memo -->a').ok, isFalse);
    });
    test('중첩 → 실패', () {
      final r = parseRegistry(
          '<!-- @feature:a --><!-- @feature:b -->x<!-- @end:b --><!-- @end:a -->');
      expect(r.ok, isFalse);
    });
    test('짝 없는 @end → 실패', () {
      expect(parseRegistry('<!-- @end:memo -->').ok, isFalse);
    });
    test('앵커 불일치 → 실패', () {
      expect(parseRegistry('<!-- @feature:memo -->x<!-- @end:calendar -->').ok,
          isFalse);
    });
  });

  group('spliceSection', () {
    test('중간 섹션 치환 + 형제/테마 보존', () {
      const block =
          '<!-- @feature:memo --><div id="memo-root">NEW</div><!-- @end:memo -->';
      final sp = spliceSection(sampleFull, block, 'memo');
      expect(sp.ok, isTrue);
      expect(sp.html, contains('NEW'));
      expect(sp.html!.contains('OLD'), isFalse); // 기존 내용 교체됨
      expect(sp.html, contains('calendar-root')); // 형제 유지
      expect(sp.html, contains('--c:#fff')); // _theme 유지
    });
    test('_theme 치환', () {
      const block =
          '<!-- @feature:_theme -->:root{--c:#000}<!-- @end:_theme -->';
      final sp = spliceSection(sampleFull, block, '_theme');
      expect(sp.ok, isTrue);
      expect(sp.html, contains('--c:#000'));
    });
    test('블록 id != target → 실패', () {
      const block = '<!-- @feature:calendar -->x<!-- @end:calendar -->';
      expect(spliceSection(sampleFull, block, 'memo').ok, isFalse);
    });
    test('블록에 전체 문서 포함 → 실패', () {
      const block =
          '<!DOCTYPE html><html><!-- @feature:memo -->x<!-- @end:memo --></html>';
      expect(spliceSection(sampleFull, block, 'memo').ok, isFalse);
    });
    test('없는 타깃 → 실패(신규는 full)', () {
      const block = '<!-- @feature:todo -->x<!-- @end:todo -->';
      expect(spliceSection(sampleFull, block, 'todo').ok, isFalse);
    });
  });

  group('applyBuild', () {
    test('END 없음 → no-end', () {
      final r = applyBuild(parsed: _mk(html: sampleFull, end: false), currentHtml: '');
      expect(r.ok, isFalse);
      expect(r.code, 'no-end');
    });
    test('full 정상', () {
      final r = applyBuild(parsed: _mk(html: sampleFull), currentHtml: '');
      expect(r.ok, isTrue);
      expect(r.html, contains('</html>'));
    });
    test('full 잘림(</html> 없음) → full-truncated', () {
      final r = applyBuild(
          parsed: _mk(html: '<!DOCTYPE html><html><body>'), currentHtml: '');
      expect(r.code, 'full-truncated');
    });
    test('full 시작 비정상 → full-start', () {
      final r = applyBuild(parsed: _mk(html: '<div>x</div>'), currentHtml: '');
      expect(r.code, 'full-start');
    });
    test('section 정상(splice 적용)', () {
      const block =
          '<!-- @feature:memo --><div id="memo-root">Z</div><!-- @end:memo -->';
      final r = applyBuild(
          parsed: _mk(scope: 'section', target: 'memo', html: block),
          currentHtml: sampleFull);
      expect(r.ok, isTrue);
      expect(r.html, contains('Z'));
      expect(r.html, contains('calendar-root'));
    });
    test('section 인데 full 받음 → 실패', () {
      final r = applyBuild(
          parsed: _mk(scope: 'section', target: 'memo', html: sampleFull),
          currentHtml: sampleFull);
      expect(r.ok, isFalse);
    });
    test('section 인데 target 없음 → no-target', () {
      final r = applyBuild(
          parsed: _mk(
              scope: 'section',
              target: '',
              html: '<!-- @feature:x -->y<!-- @end:x -->'),
          currentHtml: sampleFull);
      expect(r.code, 'no-target');
    });
  });

  group('ensureCsp', () {
    test('head 뒤 삽입 + img-src data:', () {
      final out =
          ensureCsp('<html><head><title>t</title></head><body></body></html>');
      expect(out, contains('Content-Security-Policy'));
      expect(out, contains("img-src 'self' data:"));
    });
    test('멱등 — 두 번 적용해도 meta 1개', () {
      final once = ensureCsp('<html><head></head><body></body></html>');
      final twice = ensureCsp(once);
      expect('Content-Security-Policy'.allMatches(twice).length, 1);
    });
    test('기존(약한) CSP 교체', () {
      const weak =
          '<html><head><meta http-equiv="Content-Security-Policy" content="default-src *"></head><body></body></html>';
      final out = ensureCsp(weak);
      expect(out, contains("connect-src 'none'"));
      expect(out.contains('default-src *'), isFalse);
      expect('Content-Security-Policy'.allMatches(out).length, 1);
    });
    test('head 없으면 폴백 주입', () {
      expect(ensureCsp('<html><body>x</body></html>'),
          contains('Content-Security-Policy'));
    });
  });

  group('routeEdit', () {
    const reg = ['_theme', '_shell', 'memo', 'calendar'];
    test('테마 키워드 → _theme', () {
      expect(routeEdit(request: '전체 다크모드로 바꿔', registry: reg).target, '_theme');
    });
    test('기능명 매칭 → 그 섹션', () {
      final e = routeEdit(request: 'memo 정렬 추가', registry: reg);
      expect(e.scope, 'section');
      expect(e.target, 'memo');
    });
    test('매칭 없음 → full', () {
      expect(routeEdit(request: '새 기능 추가해줘', registry: reg).scope, 'full');
    });
    test('빈 레지스트리 → full', () {
      expect(routeEdit(request: 'memo', registry: const []).scope, 'full');
    });
  });

  test('injectHostScripts — CSP + 오류 부트스트랩, 멱등', () {
    final once = injectHostScripts('<html><head></head><body>x</body></html>');
    expect(once, contains('Content-Security-Policy'));
    expect(once, contains('OTFError.postMessage'));
    final twice = injectHostScripts(once);
    expect("addEventListener('error'".allMatches(twice).length, 1);
  });
}
