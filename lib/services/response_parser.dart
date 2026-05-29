// 구분자(<<<...>>>) 기반 LLM 응답 파서 + 코드펜스 방어 제거.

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

/// 구분자(`<<<TYPE>>>` 등) 기반 파싱. 마커 위치를 찾아 섹션별로 분리한다.
ParsedResponse parseResponse(String raw) {
  final text = raw.trim();
  const markers = ['<<<TYPE>>>', '<<<MESSAGE>>>', '<<<WIKI>>>', '<<<HTML>>>'];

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
      );
    }
    return ParsedResponse(
      type: ResponseType.plan,
      message: text,
      wiki: '',
      html: '',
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

  return ParsedResponse(
    type: type,
    message: sections['<<<MESSAGE>>>'] ?? '',
    wiki: stripFences(sections['<<<WIKI>>>'] ?? ''),
    html: stripFences(sections['<<<HTML>>>'] ?? ''),
  );
}
