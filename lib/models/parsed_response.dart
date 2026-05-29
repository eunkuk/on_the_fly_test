// LLM 구분자 응답 파싱 결과 모델.

enum ResponseType { plan, build }

class ParsedResponse {
  final ResponseType type;
  final String message;
  final String wiki;
  final String html;
  final String name; // (신규 앱 생성 시) 앱 이름
  final String icon; // (신규 앱 생성 시) 단일 이모지
  final String scope; // 'full' | 'section'
  final String target; // scope=='section' 일 때 대상 섹션 id (예: memo, _theme)
  final bool endSeen; // <<<END>>> 존재 여부 — 잘림(truncation) 가드용
  const ParsedResponse({
    required this.type,
    required this.message,
    required this.wiki,
    required this.html,
    this.name = '',
    this.icon = '',
    this.scope = 'full',
    this.target = '',
    this.endSeen = false,
  });
}
