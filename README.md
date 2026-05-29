# 온더플라이(On-the-fly) 앱 빌더

명령 한 줄로 기능이 **누적**되어 자라나는 모바일 앱 셸(shell).

처음 화면에는 명령 입력창과 마이크(STT 자리표시자)만 있습니다. 설정에서 LLM API를
연동한 뒤 `메모장 만들어줘`, `캘린더 추가해줘`라고 입력하면, 외부 LLM이 자체 포함
HTML(웹 표준)을 생성하고 앱 안의 **WebView가 이를 즉시 핫 리로드**하여 기능을 더합니다.
**앱 재빌드는 없습니다.**

---

## 아키텍처

네이티브 앱(Flutter)은 화면을 고정해서 그리지 않습니다. 디바이스 제어(STT, 로컬 저장)와
생성된 코드를 구동할 **엔진(WebView)** 역할의 "그릇(셸)"입니다.

```
사용자 명령
   │
   ▼
[현재 HTML + 프로젝트 위키 + 시스템 프롬프트]  ──POST──▶  외부 LLM API
   │                                                         │
   ▼                                          구분자(<<<...>>>) 응답
응답 파싱 ── plan ──▶ 계획 표시 → [진행]/[취소]
          └ build ──▶ undo 스택 push → WebView 핫 리로드 → HTML/위키 영속 저장
```

- **두뇌**: 외부 LLM API (사용자가 키 입력).
- **메모리**: 프로젝트 위키(Markdown) — LLM이 매 빌드마다 갱신, 회귀를 막는 근거로 재사용.
- **영속**: `currentHTML`/`위키`는 `shared_preferences`에, 사용자 데이터는 WebView
  `localStorage`에 저장 → 앱을 재시작해도 자라난 앱과 데이터가 그대로 유지됩니다.

---

## 핵심 제약 (이걸 어기면 조용히 깨집니다)

1. **localStorage 영속**: `loadHtmlString`에 고정 `baseUrl`(`https://localhost/`)을 줍니다.
   baseUrl이 없으면 origin이 `null`이 되어 localStorage가 막히고 데이터 영속이 소리 없이
   깨집니다. (`lib/main.dart`의 `kBaseUrl`)
2. **생성 코드 영속**: `currentHTML`/위키를 `shared_preferences`에 저장하고, 앱 시작 시
   저장본이 있으면 그것을(없으면 씨앗 HTML을) 로드합니다.
3. **WebView**: `JavaScriptMode.unrestricted` 필수. 안드로이드 DOM storage는 기본 활성.
4. **응답 파싱은 구분자 방식**: JSON에 큰 HTML을 넣지 않습니다(escape 깨짐). stray 코드펜스도
   방어적으로 제거합니다.
5. **공급자별 포맷 분기**: OpenAI / Anthropic / Gemini / Groq / NVIDIA NIM.
6. **예외 처리**: 상태코드 검사, 90초 타임아웃, try/catch + SnackBar, 로딩 인디케이터.

> ⚠️ **API Key 보안**: 본 앱은 개인용으로 API Key를 **평문**(`shared_preferences`)으로
> 저장합니다. 배포 시에는 키를 단말에 두지 말고 **백엔드 프록시** 또는 **secure storage**를
> 사용하세요.

---

## 기술 스택

- Flutter (stable). 패키지: `webview_flutter`, `http`, `shared_preferences`.
- Android / iOS 공통.

## 실행

```bash
flutter pub get
flutter run            # 연결된 기기/에뮬레이터에서 실행
```

1. 우측 상단 **설정(⚙)** → 공급자 선택 → **API Key** 입력 → 저장.
2. 하단 입력창에 `메모장 만들어줘` → 전송.
3. 이어서 `캘린더 추가해줘` → 기존 메모를 유지한 채 기능이 누적됩니다.

### 화면

- **AppBar**: 되돌리기(↶) · 위키 보기(📖) · 설정(⚙) · 앱 초기화(↺).
- **상태 스트립**: `공급자 · 모델 · 페르소나` (탭하면 설정으로 이동, API Key 없으면 경고).
- **중앙**: WebView (로딩 오버레이).
- **계획 배너**: `plan` 응답 시 요약/질문과 함께 [진행]/[취소].
- **하단 바**: 마이크(STT 자리표시자) · 명령 입력창 · 전송.

---

## 설정 항목 (모두 영속)

| 항목 | 설명 |
|---|---|
| 공급자 | OpenAI / Anthropic / Gemini / Groq / NVIDIA NIM. **바꾸면 모델이 기본값으로 자동 설정.** |
| 모델명 | 자유 편집 (기본 모델은 자주 바뀝니다). |
| API Key | obscure 입력 (눈 아이콘으로 표시 토글). |
| Temperature | 0 ~ 1 슬라이더. |
| Max tokens | 생성 HTML이 크므로 넉넉히 (기본 8192). |
| 페르소나 | 프리셋(기본/다크 모던/따뜻한 노트/활기찬 컬러풀) + 자유 편집(손대면 "커스텀"). |
| 변경 전 확인 | **plan 먼저** 토글. 기본 OFF(즉시 적용), ON이면 항상 계획→확인 후 적용. |
| 고급 — 하네스 | "어떻게 만들지"(규칙층) 편집. 비우면 기본 하네스 사용. |

> **하네스 vs 페르소나**: 하네스 = *어떻게 만들지*(규칙층), 페르소나 = *어떤 톤/디자인으로*(정체성층).
> 최종 시스템 프롬프트 = `하네스 + "\n\n[Design Persona]\n" + 페르소나`.

### 기본 모델명 (설정에서 교체)

| 공급자 | 기본 모델 | 엔드포인트 |
|---|---|---|
| OpenAI | `gpt-4o` | `api.openai.com/v1/chat/completions` |
| Anthropic | `claude-sonnet-4-6` | `api.anthropic.com/v1/messages` |
| Gemini | `gemini-2.5-flash` | `…/v1beta/models/<MODEL>:generateContent` |
| Groq | `llama-3.3-70b-versatile` | `api.groq.com/openai/v1/chat/completions` |
| NVIDIA NIM | `meta/llama-3.3-70b-instruct` | `integrate.api.nvidia.com/v1/chat/completions` |

> **reasoning 모델 주의**: OpenAI `gpt-5.x`/`o`-시리즈는 `max_tokens` 대신
> `max_completion_tokens`를 사용하고 `temperature`를 지원하지 않을 수 있습니다.
> 앱이 이를 자동 분기합니다(`isOpenAiReasoningModel`).

---

## 응답 형식 (LLM이 따르고, 앱이 그대로 파싱)

다른 텍스트 없이 아래 구분자 섹션들로만 구성됩니다. (코드펜스 금지)

```
<<<TYPE>>>
plan | build
<<<MESSAGE>>>
(한국어) plan이면 무엇을 할지 + 질문 / build면 1~3줄 변경 요약
<<<WIKI>>>
(build에서만) 갱신된 프로젝트 위키 전체(Markdown)
<<<HTML>>>
(build에서만) 완성형 자체 포함 HTML 문서
```

- `plan` → MESSAGE 표시 후 대기. HTML 적용하지 않음.
- `build` → 직전 HTML을 undo 스택에 push → 핫 리로드 → 위키/HTML 저장 → MESSAGE 표시.

---

## 플랫폼 설정 가이드

### Android (구성 완료됨)

- **INTERNET 권한**: `android/app/src/main/AndroidManifest.xml`에 추가됨.
  ```xml
  <uses-permission android:name="android.permission.INTERNET"/>
  ```
- **minSdk 21**: `android/app/build.gradle.kts`에서 `minSdk = maxOf(21, flutter.minSdkVersion)`.
  (`webview_flutter`는 API 21+ 필요.)
- **DOM storage(localStorage)**: 안드로이드 WebView 기본 활성. 고정 `baseUrl` 덕분에
  origin이 `https://localhost`로 고정되어 영속됩니다.

### iOS

- WebView는 **WKWebView** 기반(`webview_flutter_wkwebview`) — 별도 설정 불필요.
- **ATS(App Transport Security)**: 모든 공급자 엔드포인트가 **HTTPS**이고 `baseUrl`
  (`https://localhost/`)은 실제 네트워크 요청이 아닌 `loadHTMLString`의 origin 지정용이므로
  `Info.plist`에 ATS 예외가 **필요하지 않습니다**. (평문 HTTP 호출을 추가할 경우에만
  `NSAppTransportSecurity` 예외가 필요합니다.)
- localStorage는 WKWebView의 기본 데이터 저장소에 origin별로 영속됩니다.

---

## 수용 기준 매핑

| 기준 | 구현 위치 |
|---|---|
| A. 설정 영속 | `Settings.load/save` (`shared_preferences`) |
| B. 메모장 + localStorage + 재시작 유지 | 고정 `baseUrl` + `kKeyHtml` 영속 |
| C. 캘린더 누적 + 위키 기록 | 하네스의 누적/비파괴 규칙 + `_buildUserContent`가 현재 HTML/위키 전달 |
| D. 변경 전 확인 ON → plan 먼저 | `confirmMode` → user content `Confirm mode: ON` + 계획 배너 |
| E. 되돌리기 | in-memory undo 스택(`_undo`) |
| F. 페르소나 전환 | `Settings.systemPrompt`의 `[Design Persona]` 섹션 |

---

## 범위 밖 / 다음 단계

- 실제 STT(`speech_to_text`) — 현재는 자리표시자.
- "기능별 JS 모듈 + 레지스트리" 누적 구조(현재는 단일 HTML 문서 누적).
- API Key 백엔드 프록시.

## 테스트

```bash
flutter test      # 구분자 파서/코드펜스 제거/모델 분기 단위 테스트
flutter analyze   # 정적 분석
```

## 프로젝트 구조

```
lib/main.dart        # 전체 앱: 공급자 5종 분기 · 구분자 파싱 · undo · 위키 · 영속 · 설정 UI
test/widget_test.dart# parseResponse / stripFences / 모델 분기 단위 테스트
android/             # INTERNET 권한 + minSdk 21 구성
ios/                 # WKWebView (추가 설정 불필요)
```
