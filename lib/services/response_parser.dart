// 구분자(<<<...>>>) 기반 LLM 응답 파서 + 코드펜스 방어 제거.
// 섹션화: <<<SCOPE>>>(full|section) / <<<TARGET>>>(섹션 id) / <<<END>>>(완료 표식) 추가.

import '../models/parsed_response.dart';

/// 응답에서 stray ``` 코드펜스 제거.
String stripFences(String input) {
  var t = input.trim();
  t = t.replaceFirst(RegExp(r'^```[a-zA-Z]*[ \t]*\r?\n'), '');
  t = t.replaceFirst(RegExp(r'\r?\n?```\s*$'), '');
  // 본문 중간에 단독으로 남은 펜스 라인도 제거.
  t = t.replaceAll(RegExp(r'^[ \t]*```[a-zA-Z]*[ \t]*$', multiLine: true), '');
  return t.trim();
}

/// 첫 줄만 취하고 길이를 제한(이름이 장황하게 와도 타일에 맞게).
String _firstLine(String s, [int max = 20]) {
  var t = s.trim().split('\n').first.trim();
  if (t.runes.length > max) {
    t = String.fromCharCodes(t.runes.take(max));
  }
  return t;
}

/// ICON 섹션에서 이모지 1개만 안전하게 추출. 이모지가 아니면 ''(호출부 기본값 사용).
String _sanitizeIcon(String raw) {
  final firstLine = raw.trim().split('\n').first.trim();
  if (firstLine.isEmpty) return '';
  final token = firstLine.split(RegExp(r'\s+')).first;
  if (token.runes.length > 4) return ''; // 설명문 등은 거부
  final isAscii = token.runes.every((r) => r < 0x80);
  return isAscii ? '' : token; // ASCII(영문/기호)면 이모지가 아님
}

/// TARGET 섹션 id 정규화 — 소문자 영숫자 + 밑줄(_theme/_shell)만 허용.
String _sanitizeTarget(String raw) {
  final t = raw.trim().split('\n').first.trim().toLowerCase();
  return t.replaceAll(RegExp('[^a-z0-9_]'), '');
}

/// 구분자(`<<<TYPE>>>` 등) 기반 파싱. 마커 위치를 찾아 섹션별로 분리한다.
ParsedResponse parseResponse(String raw) {
  final text = raw.trim();
  final endSeen = text.contains('<<<END>>>');
  const markers = [
    '<<<TYPE>>>',
    '<<<SCOPE>>>',
    '<<<TARGET>>>',
    '<<<NAME>>>',
    '<<<ICON>>>',
    '<<<MESSAGE>>>',
    '<<<WIKI>>>',
    '<<<HTML>>>',
    '<<<END>>>',
  ];

  final found = <MapEntry<int, String>>[];
  for (final m in markers) {
    final idx = text.indexOf(m);
    if (idx >= 0) found.add(MapEntry(idx, m));
  }
  found.sort((a, b) => a.key.compareTo(b.key));

  // 구분자가 전혀 없을 때의 방어적 폴백.
  if (found.isEmpty) {
    final lower = text.toLowerCase();
    if (lower.contains('<!doctype html') || lower.contains('<html')) {
      return ParsedResponse(
        type: ResponseType.build,
        message: '(형식 마커 없는 응답을 코드로 적용했습니다.)',
        wiki: '',
        html: stripFences(text),
        endSeen: endSeen,
      );
    }
    return ParsedResponse(
      type: ResponseType.plan,
      message: text,
      wiki: '',
      html: '',
      endSeen: endSeen,
    );
  }

  final sections = <String, String>{};
  for (var i = 0; i < found.length; i++) {
    final start = found[i].key + found[i].value.length;
    final end = (i + 1 < found.length) ? found[i + 1].key : text.length;
    sections[found[i].value] = text.substring(start, end).trim();
  }

  final typeStr = (sections['<<<TYPE>>>'] ?? '').toLowerCase();
  ResponseType type;
  if (typeStr.contains('build')) {
    type = ResponseType.build;
  } else if (typeStr.contains('plan')) {
    type = ResponseType.plan;
  } else {
    // TYPE 누락 시: HTML 이 있으면 build 로 간주.
    type = (sections['<<<HTML>>>'] ?? '').trim().isNotEmpty
        ? ResponseType.build
        : ResponseType.plan;
  }

  final scope = (sections['<<<SCOPE>>>'] ?? '').toLowerCase().contains('section')
      ? 'section'
      : 'full';

  return ParsedResponse(
    type: type,
    scope: scope,
    target: _sanitizeTarget(sections['<<<TARGET>>>'] ?? ''),
    name: _firstLine(sections['<<<NAME>>>'] ?? ''),
    icon: _sanitizeIcon(sections['<<<ICON>>>'] ?? ''),
    message: sections['<<<MESSAGE>>>'] ?? '',
    wiki: stripFences(sections['<<<WIKI>>>'] ?? ''),
    html: stripFences(sections['<<<HTML>>>'] ?? ''),
    endSeen: endSeen,
  );
}
