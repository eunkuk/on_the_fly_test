// LLM 호출 — 공급자 5종 포맷 분기, 90초 타임아웃, 상태코드 검사.

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../constants.dart';
import '../models/settings.dart';

/// OpenAI reasoning 계열(gpt-5.x, o1/o3/o4)은 max_tokens 대신
/// max_completion_tokens 를 쓰고 temperature 를 지원하지 않을 수 있다.
bool isOpenAiReasoningModel(String model) {
  final m = model.toLowerCase();
  return m.startsWith('gpt-5') ||
      m.startsWith('o1') ||
      m.startsWith('o3') ||
      m.startsWith('o4');
}

String _short(String s, [int n = 400]) =>
    s.length <= n ? s : '${s.substring(0, n)}…';

/// 공급자별 포맷으로 LLM 호출. 성공 시 본문 텍스트(content) 반환.
/// 실패 시 Exception(상태코드/타임아웃/파싱) throw.
Future<String> callLlm(Settings s, String system, String user) async {
  late Uri uri;
  final headers = <String, String>{'Content-Type': 'application/json'};
  late Object body;
  late String Function(dynamic json) extract;

  final bool openaiCompatible = s.provider == Provider.openai ||
      s.provider == Provider.groq ||
      s.provider == Provider.nvidia;

  if (openaiCompatible) {
    const endpoints = {
      Provider.openai: 'https://api.openai.com/v1/chat/completions',
      Provider.groq: 'https://api.groq.com/openai/v1/chat/completions',
      Provider.nvidia: 'https://integrate.api.nvidia.com/v1/chat/completions',
    };
    uri = Uri.parse(endpoints[s.provider]!);
    headers['Authorization'] = 'Bearer ${s.apiKey}';
    final reasoning =
        s.provider == Provider.openai && isOpenAiReasoningModel(s.model);
    final m = <String, dynamic>{
      'model': s.model,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
    };
    if (reasoning) {
      // reasoning 모델: max_completion_tokens 사용, temperature 생략.
      m['max_completion_tokens'] = s.maxTokens;
    } else {
      m['max_tokens'] = s.maxTokens;
      m['temperature'] = s.temperature;
    }
    body = m;
    extract = (j) => j['choices'][0]['message']['content'] as String;
  } else if (s.provider == Provider.anthropic) {
    uri = Uri.parse('https://api.anthropic.com/v1/messages');
    headers['x-api-key'] = s.apiKey;
    headers['anthropic-version'] = '2023-06-01';
    body = <String, dynamic>{
      'model': s.model,
      'max_tokens': s.maxTokens,
      'temperature': s.temperature,
      'system': system,
      'messages': [
        {'role': 'user', 'content': user},
      ],
    };
    extract = (j) {
      final list = (j['content'] as List?) ?? const [];
      final buf = StringBuffer();
      for (final blk in list) {
        if (blk is Map && blk['type'] == 'text') buf.write(blk['text']);
      }
      if (buf.isEmpty && list.isNotEmpty) {
        buf.write(list.first['text'] ?? '');
      }
      return buf.toString();
    };
  } else {
    // Gemini
    uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/${s.model}:generateContent',
    );
    headers['x-goog-api-key'] = s.apiKey;
    body = <String, dynamic>{
      'systemInstruction': {
        'parts': [
          {'text': system},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': user},
          ],
        },
      ],
      'generationConfig': {
        'maxOutputTokens': s.maxTokens,
        'temperature': s.temperature,
      },
    };
    extract = (j) {
      final cands = j['candidates'] as List?;
      if (cands == null || cands.isEmpty) {
        final fb = j['promptFeedback'];
        throw Exception('Gemini 응답에 candidates 없음'
            '${fb != null ? ' (promptFeedback: $fb)' : ' (안전 필터/빈 응답 가능)'}');
      }
      final parts = cands.first['content']?['parts'] as List?;
      if (parts == null) {
        throw Exception(
            'Gemini 응답 형식 오류 (finishReason: ${cands.first['finishReason']})');
      }
      final buf = StringBuffer();
      for (final p in parts) {
        if (p is Map && p['text'] != null) buf.write(p['text']);
      }
      return buf.toString();
    };
  }

  final http.Response resp;
  try {
    resp = await http
        .post(uri, headers: headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 90));
  } on TimeoutException {
    throw Exception('시간 초과(90초). 네트워크 또는 모델 응답이 너무 깁니다.');
  }

  if (resp.statusCode < 200 || resp.statusCode >= 300) {
    throw Exception(
        'API 오류 ${resp.statusCode}: ${_short(utf8.decode(resp.bodyBytes))}');
  }

  final dynamic json = jsonDecode(utf8.decode(resp.bodyBytes));
  final content = extract(json);
  if (content.trim().isEmpty) {
    throw Exception('빈 응답을 받았습니다.');
  }
  return content;
}
