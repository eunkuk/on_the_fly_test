// LLM 구분자 응답 파싱 결과 모델.

enum ResponseType { plan, build }

class ParsedResponse {
  final ResponseType type;
  final String message;
  final String wiki;
  final String html;
  const ParsedResponse({
    required this.type,
    required this.message,
    required this.wiki,
    required this.html,
  });
}
