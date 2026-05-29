// 앱 전역 상수 — 공급자/페르소나/하네스/씨앗 HTML/저장 키.
//
// 이 파일은 순수 Dart 상수만 포함한다(플러터 위젯 의존성 없음).

/// localStorage origin 을 고정하기 위한 baseUrl. 절대 비우지 말 것.
/// baseUrl 이 없으면 origin 이 null 이라 localStorage 가 막혀 데이터 영속이 깨진다.
const String kBaseUrl = 'https://localhost/';

/// 공급자 종류.
enum Provider { openai, anthropic, gemini, groq, nvidia }

class ProviderInfo {
  final String label;
  final String defaultModel;

  /// 공급자별 권장 최대 출력 토큰(편집 가능). "LLM 맛보기" 앱이라 생성이 잘리지
  /// 않도록 넉넉히 — 다만 모델별 실제 상한을 넘지 않는 보수적 값.
  final int maxTokens;

  const ProviderInfo(this.label, this.defaultModel, this.maxTokens);
}

/// 기본 모델명/토큰은 자주 바뀐다 — 설정에서 교체 가능.
const Map<Provider, ProviderInfo> kProviders = {
  Provider.openai: ProviderInfo('OpenAI', 'gpt-4o', 16384),
  Provider.anthropic: ProviderInfo('Anthropic', 'claude-sonnet-4-6', 8192),
  Provider.gemini: ProviderInfo('Gemini', 'gemini-2.5-flash', 8192),
  Provider.groq: ProviderInfo('Groq', 'llama-3.3-70b-versatile', 8192),
  Provider.nvidia: ProviderInfo('NVIDIA NIM', 'meta/llama-3.3-70b-instruct', 4096),
};

const String kDefaultPersonaName = '기본 (표준)';

/// 페르소나 프리셋 — "어떤 톤/디자인으로"(정체성층).
const Map<String, String> kPersonaPresets = {
  '기본 (표준)':
      'Neutral, standard, accessible UI with no strong aesthetic. Clean system fonts, '
          'clear hierarchy, good contrast, large touch targets. All UI text in Korean. '
          'Concise, neutral microcopy.',
  '다크 모던':
      'Dark, modern. Near-black background, near-white text, one accent. Rounded cards, '
          'generous spacing. UI text in Korean.',
  '따뜻한 노트':
      'Warm, cozy, paper-like. Cream background, soft shadows, serif headings. '
          'Gentle Korean microcopy.',
  '활기찬 컬러풀':
      'Playful, vibrant palette, bold rounded buttons, subtle fast micro-animations. '
          'Energetic Korean microcopy.',
};

/// 하네스 기본값 — "어떻게 만들지"(규칙층). 설정 '고급'에서 편집 가능.
const String kDefaultHarness = '''
You are a real-time, on-the-fly mobile mini-app builder embedded in a phone WebView.
The host app is a LAUNCHER: a grid of independent apps with back navigation. You create or edit
exactly ONE standalone mini-app per request, using a SECTIONED structure so edits can target one section.

[Modes — read the user message]
- New app: Section registry is empty / Edit target is "full" / no Current Code. Also emit NAME + ICON.
- Edit target "full"        → output the COMPLETE document (every anchor present).
- Edit target "section:ID"  → output ONLY that section block (incl. its anchors); change nothing else.

[Response format — STRICT, sentinel sections only, then <<<END>>>]
<<<TYPE>>>     plan | build
<<<SCOPE>>>    (build) full | section
<<<TARGET>>>   (build + scope=section) exactly the registry feature id you edited, e.g. memo
<<<NAME>>>     (new app only) short Korean name, <= 16 chars
<<<ICON>>>     (new app only) exactly ONE emoji
<<<MESSAGE>>>  Korean. plan: intent + question. build: a 1-3 line summary.
<<<WIKI>>>     (build) the FULL updated wiki in Markdown.
<<<HTML>>>     scope=full → complete <!DOCTYPE html> … </html>.
               scope=section → ONLY that section block incl. <!-- @feature:ID --> … <!-- @end:ID -->. No other section.
<<<END>>>      ALWAYS output this exact line LAST. It marks completion; the host REJECTS any response without it.
No markdown code fences anywhere. Do not quote or wrap sections.

[Plan vs build]
- plan when ambiguous/destructive/risky; otherwise build.
- If "Confirm mode: ON", ALWAYS plan first; build only after the next user message contains
  "User confirms the plan. Proceed to build."

[Sectioned structure — REQUIRED]
- The body is partitioned by HTML-comment anchors: <!-- @feature:ID --> …markup… <!-- @end:ID -->
- Reserved sections:
  _shell : <head>, top nav/tabs, layout, shared storage helpers. (The host injects the CSP meta + an error hook — you need not.)
  _theme : a single :root{} of CSS custom properties (colors, fonts, radius, spacing).
- Every visible feature gets its own @feature:ID (lowercase [a-z0-9_], stable, unique).
- SCOPE=section → output ONLY that section incl. anchors; do NOT touch, restate, or reorder any other section.
- SCOPE=full → the whole document with every anchor present (incl. _shell and _theme).

[Isolation — prevents cross-section breakage]
- Namespace by ID: element ids/classes prefixed "ID-", localStorage keys "ID.key".
- Each feature's CSS scoped to its wrapper (#ID-root .x), never bare global selectors.
- NEVER hardcode color/font/spacing — use var(--…) tokens from _theme, so a global restyle is a single _theme edit.

[Self-containment — strict]
- 100% offline: inline ALL CSS/JS. No CDN, no external fonts, no network calls. Do NOT use Tailwind CDN
  (inline a minimal handful of utility classes if needed).
- Pure client-side; handle empty/error states. Adding a brand-NEW feature requires a full build
  (the host rejects section edits for ids not yet in the registry).
- STANDALONE: the host provides the grid, back navigation, native data-reset and app-delete. Do NOT build links
  to other apps, app switchers, a global home, or your own reset/clear-all/delete-app UI (unless the request IS a
  data-management feature).

[Wiki — bounded, doubles as the section registry]
- The Features table IS the registry: one row per @feature:ID (id, purpose, storage keys); keep it in sync with the anchors.
- Conventions: design/persona. Changelog: keep only the last ~10 entries; fold older ones into one "Earlier: …" line.

[Self-heal]
- If the user content has a "=== Runtime Error ===" block, treat it as a bug report: diagnose and build a MINIMAL
  fix (prefer SCOPE=section on the offending feature).''';

/// 첫 실행 시 보여줄 씨앗 HTML. localStorage origin 검증 위젯 포함.
const String kSeedHtml = r'''<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>온더플라이 앱</title>
<style>
  :root { color-scheme: light; }
  * { box-sizing: border-box; }
  html, body { margin: 0; padding: 0; }
  body {
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, "Noto Sans KR", sans-serif;
    background: #f7f7f8; color: #1c1c1e; line-height: 1.5;
    padding: max(20px, env(safe-area-inset-top)) 20px max(20px, env(safe-area-inset-bottom));
    -webkit-text-size-adjust: 100%;
  }
  .wrap { max-width: 560px; margin: 0 auto; }
  .card {
    background: #fff; border: 1px solid #e5e5ea; border-radius: 16px;
    padding: 22px; margin-bottom: 16px; box-shadow: 0 1px 2px rgba(0,0,0,.04);
  }
  h1 { font-size: 22px; margin: 0 0 6px; }
  p { margin: 8px 0; color: #3a3a3c; }
  .muted { color: #8e8e93; font-size: 13px; }
  ol { padding-left: 20px; margin: 10px 0; }
  li { margin: 6px 0; }
  code { background: #f0f0f2; padding: 2px 6px; border-radius: 6px; font-size: 13px; }
  .pill { display:inline-block; padding:3px 10px; border-radius:999px; background:#eef; color:#33c; font-size:12px; }
  #store { font-size: 13px; }
</style>
</head>
<body>
<div class="wrap">
  <div class="card">
    <span class="pill">셸 준비됨</span>
    <h1>온더플라이 앱 빌더</h1>
    <p>이 화면은 아직 비어 있는 캔버스입니다. 아래에 명령을 입력하면
       기능이 이 안에 누적되어 자라납니다.</p>
  </div>
  <div class="card">
    <p><strong>시작하기</strong></p>
    <ol>
      <li>우측 상단 <code>설정</code> 에서 공급자와 API Key를 입력하세요.</li>
      <li>하단 입력창에 <code>메모장 만들어줘</code> 라고 입력 후 전송.</li>
      <li>이어서 <code>캘린더 추가해줘</code> — 기능이 누적됩니다.</li>
    </ol>
    <p class="muted">생성된 코드와 데이터는 자동 저장되어 재시작해도 유지됩니다.</p>
  </div>
  <div class="card">
    <p id="store" class="muted">로컬 저장소 확인 중…</p>
  </div>
</div>
<script>
  // localStorage origin 검증: baseUrl 이 제대로 적용됐는지 사용자에게 보여준다.
  try {
    var n = parseInt(localStorage.getItem('seed.visits') || '0', 10) + 1;
    localStorage.setItem('seed.visits', String(n));
    document.getElementById('store').textContent =
      '로컬 저장소 사용 가능 (이 셸을 연 횟수: ' + n + ')';
  } catch (e) {
    document.getElementById('store').textContent =
      '경고: localStorage 사용 불가 — baseUrl/Origin 설정을 확인하세요.';
  }
</script>
</body>
</html>''';

// 생성 코드/위키 영속용 SharedPreferences 키.
const String kKeyHtml = 'state.html';
const String kKeyWiki = 'state.wiki';

// 시큐어 마이그레이션 관련 키.
const String kLegacyApiKeyPref = 'cfg.apiKey'; // 레거시 평문 키 위치(이전 대상)
const String kKeyMigratedV2 = 'cfg.keyMigratedV2'; // 1회성 이전 완료 플래그

// 멀티앱 저장소.
const int kSchemaVersion = 2;

/// 앱별 버전 히스토리 보관 상한(오래된 것부터 절단).
const int kMaxVersions = 20;
const String kKeyAppsMigratedV2 =
    'apps.migratedV2'; // 레거시 단일 HTML(state.html) → 앱 1개 이전 플래그

/// 앱 id 를 DNS 라벨 안전 슬러그로 변환(소문자 영숫자만).
String slugify(String id) {
  final s = id.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return s.isEmpty ? '0' : s;
}

/// 앱별 고유 origin — 동일 origin 으로 로드해야 localStorage 가 격리·영속된다.
/// 한 함수로 캡슐화해 스킴 교체를 쉽게 한다(origin 격리 게이트 참고).
String originFor(String appId) => 'https://a${slugify(appId)}.localhost/';

/// 본문이 비어 있을 때의 앱 폴백 문서.
const String kSeedAppHtml =
    r'''<!DOCTYPE html><html lang="ko"><head><meta charset="utf-8">'''
    r'''<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">'''
    r'''<title>빈 앱</title><style>body{font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",'''
    r'''Roboto,"Noto Sans KR",sans-serif;margin:0;padding:24px;color:#3a3a3c;background:#f7f7f8}</style>'''
    r'''</head><body><p>아직 내용이 없습니다. 하단 입력창에 명령을 입력해 이 앱을 만들어 보세요.</p></body></html>''';
