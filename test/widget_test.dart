// 구분자(sentinel) 응답 파서 및 코드펜스 제거 단위 테스트.
//
// HTML 핫 리로드의 정확성은 parseResponse 의 정확성에 달려 있으므로,
// build/plan 분기, 마커 순서 무관 추출, stray 코드펜스 제거를 검증한다.

import 'package:flutter_test/flutter_test.dart';
import 'package:onthefly/models/parsed_response.dart';
import 'package:onthefly/services/llm_client.dart';
import 'package:onthefly/services/response_parser.dart';

void main() {
  group('parseResponse', () {
    test('build 응답에서 TYPE/MESSAGE/WIKI/HTML 추출', () {
      const raw = '''
<<<TYPE>>>
build
<<<MESSAGE>>>
메모장 기능을 추가했습니다.
<<<WIKI>>>
# Project
## Features
- Memo (memo.items)
<<<HTML>>>
<!DOCTYPE html><html><body>memo</body></html>''';

      final r = parseResponse(raw);
      expect(r.type, ResponseType.build);
      expect(r.message, '메모장 기능을 추가했습니다.');
      expect(r.wiki, contains('Memo (memo.items)'));
      expect(r.html, '<!DOCTYPE html><html><body>memo</body></html>');
    });

    test('plan 응답은 HTML 없이 메시지만', () {
      const raw = '''
<<<TYPE>>>
plan
<<<MESSAGE>>>
메모장을 만들까요? 색상 테마를 정해주세요.''';

      final r = parseResponse(raw);
      expect(r.type, ResponseType.plan);
      expect(r.message, contains('색상 테마'));
      expect(r.html, isEmpty);
    });

    test('HTML 섹션의 stray 코드펜스 제거', () {
      const raw = '''
<<<TYPE>>>
build
<<<MESSAGE>>>
ok
<<<HTML>>>
```html
<!DOCTYPE html><html></html>
```''';

      final r = parseResponse(raw);
      expect(r.html, '<!DOCTYPE html><html></html>');
    });

    test('WIKI 섹션의 stray 코드펜스도 제거', () {
      const raw = '''
<<<TYPE>>>
build
<<<MESSAGE>>>
ok
<<<WIKI>>>
```markdown
# Project
## Features
- Memo
```
<<<HTML>>>
<!DOCTYPE html><html></html>''';

      final r = parseResponse(raw);
      expect(r.wiki.startsWith('```'), isFalse);
      expect(r.wiki.trimRight().endsWith('```'), isFalse);
      expect(r.wiki, contains('## Features'));
    });

    test('TYPE 누락 + HTML 존재 → build 로 폴백', () {
      const raw = '''
<<<MESSAGE>>>
ok
<<<HTML>>>
<!DOCTYPE html><html></html>''';

      final r = parseResponse(raw);
      expect(r.type, ResponseType.build);
      expect(r.html, contains('<!DOCTYPE html>'));
    });

    test('마커가 전혀 없고 HTML 만 있는 응답 → build 폴백', () {
      const raw = '<!DOCTYPE html><html><body>x</body></html>';
      final r = parseResponse(raw);
      expect(r.type, ResponseType.build);
      expect(r.html, contains('<body>x</body>'));
    });

    test('마커도 HTML 도 없는 자유 텍스트 → plan 폴백', () {
      const raw = '무엇을 만들어 드릴까요?';
      final r = parseResponse(raw);
      expect(r.type, ResponseType.plan);
      expect(r.message, '무엇을 만들어 드릴까요?');
    });

    test('CREATE 응답에서 NAME/ICON 추출', () {
      const raw = '''
<<<TYPE>>>
build
<<<NAME>>>
메모장
<<<ICON>>>
📝
<<<MESSAGE>>>
메모 앱을 만들었습니다.
<<<WIKI>>>
# Memo
<<<HTML>>>
<!DOCTYPE html><html></html>''';
      final r = parseResponse(raw);
      expect(r.type, ResponseType.build);
      expect(r.name, '메모장');
      expect(r.icon, '📝');
      expect(r.html, contains('<!DOCTYPE html>'));
    });

    test('NAME/ICON 부재 시 기본값(빈 문자열)', () {
      const raw = '''
<<<TYPE>>>
build
<<<MESSAGE>>>
ok
<<<HTML>>>
<!DOCTYPE html><html></html>''';
      final r = parseResponse(raw);
      expect(r.name, isEmpty);
      expect(r.icon, isEmpty);
    });

    test('ICON 이 이모지가 아니면 거부(빈 문자열)', () {
      const raw = '''
<<<TYPE>>>
build
<<<ICON>>>
memo app icon
<<<HTML>>>
<!DOCTYPE html><html></html>''';
      final r = parseResponse(raw);
      expect(r.icon, isEmpty);
    });

    test('SCOPE/TARGET/END 추출 (section)', () {
      const raw = '''
<<<TYPE>>>
build
<<<SCOPE>>>
section
<<<TARGET>>>
memo
<<<MESSAGE>>>
메모 섹션만 수정
<<<HTML>>>
<!-- @feature:memo --><div>x</div><!-- @end:memo -->
<<<END>>>''';
      final r = parseResponse(raw);
      expect(r.type, ResponseType.build);
      expect(r.scope, 'section');
      expect(r.target, 'memo');
      expect(r.endSeen, isTrue);
      expect(r.html.contains('<<<END>>>'), isFalse); // HTML은 END 앞까지만
      expect(r.html, contains('@feature:memo'));
    });

    test('SCOPE 기본 full, END 없으면 endSeen=false', () {
      const raw = '''
<<<TYPE>>>
build
<<<HTML>>>
<!DOCTYPE html><html></html>''';
      final r = parseResponse(raw);
      expect(r.scope, 'full');
      expect(r.target, isEmpty);
      expect(r.endSeen, isFalse);
    });

    test('TARGET 정규화 (_theme 유지, 공백/대문자 제거)', () {
      const raw = '''
<<<TYPE>>>
build
<<<SCOPE>>>
section
<<<TARGET>>>
 _Theme
<<<HTML>>>
<!-- @feature:_theme -->:root{}<!-- @end:_theme -->
<<<END>>>''';
      final r = parseResponse(raw);
      expect(r.target, '_theme');
    });
  });

  group('stripFences', () {
    test('앞뒤 ```html / ``` 제거', () {
      expect(stripFences('```html\n<p>hi</p>\n```'), '<p>hi</p>');
    });

    test('펜스가 없으면 그대로', () {
      expect(stripFences('<p>hi</p>'), '<p>hi</p>');
    });
  });

  group('isOpenAiReasoningModel', () {
    test('gpt-5.x / o-시리즈 감지', () {
      expect(isOpenAiReasoningModel('gpt-5.4'), isTrue);
      expect(isOpenAiReasoningModel('o3-mini'), isTrue);
      expect(isOpenAiReasoningModel('gpt-4o'), isFalse);
    });
  });
}
