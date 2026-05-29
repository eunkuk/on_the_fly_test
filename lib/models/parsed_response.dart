// LLM 구분자 응답 파싱 결과 모델.

enum ResponseType { plan, build }

class ParsedResponse {
  final ResponseType type;
  final String message;
  final String wiki;
  final String html;
  final String name; // (생성 시) 앱 이름
  final String icon; // (생성 시) 단일 이모지
  const ParsedResponse({
    required this.type,
    required this.message,
    required this.wiki,
    required this.html,
    this.name = '',
    this.icon = '',
  });
}
