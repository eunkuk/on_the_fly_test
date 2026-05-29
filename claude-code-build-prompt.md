# Claude Code 빌드 프롬프트 — 실시간 온더플라이(On-the-fly) 앱 빌더 (v2)

> **사용법**: 아래 `===` 사이 전체를 Claude Code에 그대로 붙여넣으세요. Claude Code가 Flutter 프로젝트를 처음부터 구현합니다.

====================================================================

[역할 및 목표]
너는 수석 Flutter 아키텍트다. "실시간 온더플라이 앱 빌더"를 구현한다. 처음엔 명령 입력창과 마이크(STT 플레이스홀더)만 있고, 사용자가 LLM API를 연동한 뒤 "메모장 만들어줘", "캘린더 추가해줘"라고 말하면, 외부 LLM이 웹 표준 코드(HTML/CSS/JS)를 생성하고, 앱 안의 WebView가 이를 즉시 핫 리로드하여 기능을 **누적** 추가한다.

[아키텍처 요약]
- 네이티브 앱(Flutter)은 화면을 고정해서 그리지 않는다. 디바이스 제어(STT, 로컬 저장 등)와 코드를 구동할 엔진(WebView) 역할의 "그릇(셸)"이다.
- 성장 메커니즘: 사용자 명령 → (현재 HTML + 프로젝트 위키 + 시스템 프롬프트)를 LLM API에 POST → 응답을 파싱해 plan이면 확인을 받고, build면 HTML을 WebView에 핫 리로드. 앱 재빌드 없음.
- 두뇌는 외부 LLM API(사용자가 키 입력).

[기술 스택]
- Flutter (최신 안정). 패키지: `webview_flutter`, `http`, `shared_preferences`.
- 안드로이드/iOS 공통 지원.

[★ 반드시 지켜야 할 핵심 제약 — 이걸 어기면 조용히 깨진다]
1. **localStorage 영속**: `loadHtmlString`에 반드시 고정 `baseUrl`(예: `https://localhost/`)을 줘라. baseUrl이 없으면 origin이 null이라 localStorage가 막혀, 데이터 영속이 소리 없이 깨진다.
2. **생성 코드 영속**: currentHTML과 위키를 `shared_preferences`에 저장하라. 앱 시작 시 저장된 HTML이 있으면 그것을(없으면 씨앗을) 로드한다. 이게 없으면 재시작 때 자라난 앱이 씨앗으로 초기화된다(치명적).
3. **WebView**: `JavaScriptMode.unrestricted` 필수. 안드로이드 DOM storage 활성 확인.
4. **응답 파싱은 구분자 방식**(아래 [응답 형식]). JSON에 HTML을 넣지 마라 — 큰 HTML의 escape가 깨진다. 방어적으로 stray ```fence도 제거.
5. **공급자별 포맷 분기**(아래 스펙).
6. **예외 처리**: 상태코드 검사, 타임아웃(~90s), try/catch + SnackBar, 로딩 인디케이터.
7. **키 보안 주석**: API Key 평문 저장(개인용). "배포 시 백엔드 프록시/secure storage 권장" 주석.
8. **reasoning 모델 주석**: OpenAI gpt-5.x 등은 `max_tokens` 대신 `max_completion_tokens`, `temperature` 미지원 가능.

[응답 형식 — LLM이 따라야 하며, 앱이 이대로 파싱]
LLM 응답은 아래 구분자 섹션들로만 구성된다(다른 텍스트 금지):
```
<<<TYPE>>>
plan      또는      build
<<<MESSAGE>>>
(한국어) plan이면 무엇을 할지 + 질문. build면 무엇을 바꿨는지 1~3줄 요약.
<<<WIKI>>>
(build에서만) 갱신된 프로젝트 위키 전체(Markdown). plan이면 생략.
<<<HTML>>>
(build에서만) 완성형 자체 포함 HTML 문서(<!DOCTYPE html> ... </html>). plan이면 생략.
```
앱 파싱: 구분자로 split → TYPE/MESSAGE/WIKI/HTML 추출.
- TYPE=plan → MESSAGE를 보여주고 대기(진행/취소). HTML 적용하지 않음.
- TYPE=build → 현재 HTML을 undo 스택에 push → HTML 핫 리로드 → 위키 저장 → MESSAGE를 변경요약으로 표시.

[공급자에 보낼 user content 형식]
```
=== Confirm mode: ON|OFF ===           (설정의 '변경 전 확인' 토글 상태)
=== Project Wiki ===
<현재 위키 또는 (empty)>
=== Current Code ===
<현재 HTML>
=== End Current Code ===
User request: <명령>
```
사용자가 plan을 승인하면, 같은 요청에 "User confirms the plan. Proceed to build." 를 덧붙여 다시 보낸다(→ build 응답 유도).

[LLM 공급자 스펙]
system 역할에 "시스템 프롬프트(하네스+페르소나)"를, user 역할에 위 user content를 전달.
- OpenAI / Groq / NVIDIA NIM — OpenAI chat completions 동일:
  - 엔드포인트: OpenAI `https://api.openai.com/v1/chat/completions`, Groq `https://api.groq.com/openai/v1/chat/completions`, NVIDIA `https://integrate.api.nvidia.com/v1/chat/completions`
  - 헤더 `Authorization: Bearer <KEY>` / 본문 `{model,max_tokens,temperature,messages:[{role:"system",content:SYS},{role:"user",content:USER}]}` / 파싱 `choices[0].message.content`
- Anthropic:
  - `https://api.anthropic.com/v1/messages` / 헤더 `x-api-key`,`anthropic-version: 2023-06-01` / 본문 `{model,max_tokens,temperature,system:SYS,messages:[{role:"user",content:USER}]}` / 파싱 `content[0].text`
- Gemini:
  - `https://generativelanguage.googleapis.com/v1beta/models/<MODEL>:generateContent` / 헤더 `x-goog-api-key` / 본문 `{systemInstruction:{parts:[{text:SYS}]},contents:[{role:"user",parts:[{text:USER}]}],generationConfig:{maxOutputTokens,temperature}}` / 파싱 `candidates[0].content.parts[0].text`

기본 모델명(자주 바뀜 — 설정에서 교체): OpenAI `gpt-4o`(최신 gpt-5.4/5.5), Anthropic `claude-sonnet-4-6`, Gemini `gemini-2.5-flash`(최신 gemini-3.5-flash), Groq `llama-3.3-70b-versatile`, NVIDIA `meta/llama-3.3-70b-instruct`.

[설정(영속) 명세 — shared_preferences]
- 공급자(드롭다운). 바꾸면 모델을 기본값으로 자동 설정.
- 모델명(편집), API Key(obscure), Temperature(0~1), Max tokens.
- 페르소나: 프리셋 + 자유 편집(아래). 텍스트 손대면 "커스텀".
- **변경 전 확인(plan 먼저) 토글** — 기본 OFF(끄면 즉시 적용, 켜면 항상 plan→확인).
- 하네스: '고급'에서 편집(monospace). 비우면 기본값.
- "기본값 초기화(API Key 유지)" + "저장".
- (자동) currentHTML/위키도 영속 저장.

[하네스 + 페르소나]
개념: **하네스 = "어떻게 만들지"(규칙층)**, **페르소나 = "어떤 톤/디자인으로"(정체성층)**. 최종 시스템 프롬프트 = `하네스 + "\n\n[Design Persona]\n" + 페르소나`.

- 하네스 기본값(그대로 상수로 embed):
"""
You are a real-time, on-the-fly mobile app feature builder embedded in a phone WebView.
You receive the CURRENT HTML, a PROJECT WIKI (your accumulated memory of this app), a confirm-mode flag,
and a user request. You either propose a plan or build the change.

[Response format — STRICT, sentinel sections only, nothing else]
<<<TYPE>>>
plan  (request is vague, large, or destructive — describe intent and ask) OR build (clear & safe — produce now)
<<<MESSAGE>>>
Korean. If plan: what you will do + any question. If build: a 1-3 line summary of what changed.
<<<WIKI>>>
(build only) The FULL updated project wiki in Markdown. Omit for plan.
<<<HTML>>>
(build only) The COMPLETE self-contained HTML document. Omit for plan.
No markdown code fences anywhere. Do not quote or wrap sections.

[Plan vs build]
- Use plan when the request is ambiguous, would delete/replace existing features, or is risky; otherwise build.
- If "Confirm mode: ON", ALWAYS respond with plan first for any change; only build after the user confirms
  (the user message will then contain "User confirms the plan. Proceed to build.").

[HTML rules]
- One fully self-contained HTML document (<!DOCTYPE html> ... </html>). Inline ALL CSS and JS. Tailwind via CDN allowed.
- Mobile-first: responsive, touch targets >=44px, no horizontal scroll, respect safe areas.
- Persistence: use localStorage for ALL user data (namespaced keys, e.g. "memo.items"); read & render on load.
- Cumulative & non-destructive: keep EVERY existing feature working; add alongside; never remove/break prior
  features unless explicitly told. Provide simple top navigation (tabs/sections) so features coexist.
- Single page only; pure client-side; no external nav, no server calls, no build-step frameworks; handle empty/error states.

[Wiki rules]
- The wiki is your project memory; keep it concise and structured. Sections:
  Features (name, purpose, localStorage keys, key UI), Conventions (design/persona, navigation),
  Changelog (one dated bullet per change).
- On every build, update the wiki to reflect the new state. Use it + the current HTML to avoid regressions.
"""

- 페르소나 프리셋(상수 맵으로 embed). 기본값은 "기본 (표준)" — 공용/중립:
  - "기본 (표준)": Neutral, standard, accessible UI with no strong aesthetic. Clean system fonts, clear hierarchy, good contrast, large touch targets. All UI text in Korean. Concise, neutral microcopy.
  - "다크 모던": Dark, modern. Near-black background, near-white text, one accent. Rounded cards, generous spacing. UI text in Korean.
  - "따뜻한 노트": Warm, cozy, paper-like. Cream background, soft shadows, serif headings. Gentle Korean microcopy.
  - "활기찬 컬러풀": Playful, vibrant palette, bold rounded buttons, subtle fast micro-animations. Energetic Korean microcopy.

[런타임 동작 메커니즘]
1. 앱 시작 → 저장된 currentHTML(없으면 씨앗) + 위키 로드, baseUrl과 함께 WebView에 로드.
2. 명령 입력 → 위 user content 구성 → 공급자 포맷으로 POST.
3. 응답 파싱: plan이면 MESSAGE 보여주고 진행/취소 대기. build면 undo 스택에 직전 HTML push → 핫 리로드 → 위키/HTML 저장 → MESSAGE 요약 표시.
4. 다음 명령은 직전 HTML+위키 기반으로 누적.

[화면 레이아웃 — 단일 화면 + 설정 화면]
- 메인 AppBar: 제목 + 되돌리기(↶ undo) + 위키 보기(📖) + 설정(⚙) + 앱 초기화(↺).
- 상태 스트립: 공급자·모델·페르소나(탭하면 설정). API Key 없으면 경고.
- 중앙: WebView(Expanded, 로딩 오버레이).
- plan 응답 시: MESSAGE를 배너/다이얼로그로 보여주고 [진행]/[취소].
- 하단 바: 마이크(STT 플레이스홀더) + 명령 입력창 + 전송. build 후 MESSAGE는 SnackBar/로그로.
- 위키 보기: 현재 위키(Markdown 텍스트)를 보여주는 별도 화면(읽기 전용이면 충분).
- 설정 화면: 위 [설정 명세] 모든 필드 + '변경 전 확인' 토글. '고급'에 하네스 편집.

[산출물]
1. `pubspec.yaml`. 2. `lib/main.dart` 전체(예외처리·공급자 5종 분기·구분자 파싱·undo·위키·영속). 3. 플랫폼 설정 가이드(안드로이드 INTERNET+minSdk21, iOS WKWebView/HTTPS). 4. README.

[수용 기준]
- A. 설정(공급자/모델/키/토글) 저장 후 재시작해도 유지.
- B. "메모장 만들어줘" → 메모 렌더 + localStorage 영속. **앱 재시작해도 메모장 UI와 데이터가 그대로**.
- C. 이어서 "캘린더 추가" → 메모 유지한 채 누적. 위키에 두 기능이 기록됨.
- D. '변경 전 확인' ON이면 먼저 plan(요약+질문)이 뜨고, [진행] 눌러야 build 적용.
- E. 잘못된 변경 후 되돌리기(↶)로 직전 상태 복구.
- F. 페르소나를 "다크 모던"으로 바꾸면 이후 생성물 톤이 바뀜.

[범위 밖 / 다음 단계]
- 실제 STT(speech_to_text), "기능별 JS 모듈+레지스트리" 누적 구조, API Key 백엔드 프록시.

[작업 방식]
- 파일 구조와 구현 계획을 짧게 보고하고 시작. 단계마다 컴파일 확인. 막히면 정확한 에러와 함께 멈춰 보고.

====================================================================
