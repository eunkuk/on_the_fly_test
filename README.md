# 온더플라이(On-the-fly) — AI 미니앱 런처

명령 한 줄로 AI가 **독립 미니앱**을 만들어 홈 **바둑판 그리드**에 추가하는 모바일 런처.

처음엔 빈 그리드와 명령 입력창만 있습니다. 설정에서 LLM API를 연동한 뒤
`메모장 만들어줘`라고 입력하면, 외부 LLM이 자체 포함 HTML(웹 표준)을 생성하고
앱이 이를 **독립 앱 타일**로 홈에 추가합니다. 타일을 탭하면 그 앱 전용 페이지(WebView)로
이동하고, 앱 안에서 다시 명령하면 **그 앱만** 진화합니다. 앱 재빌드는 없습니다.

---

## 아키텍처

네이티브 앱(Flutter)은 **런처 셸**입니다. 디바이스 제어(시큐어 저장, STT 자리표시자)와
생성된 코드를 구동할 엔진(WebView)을 제공하고, 각 AI 생성 기능을 독립 "앱"으로 관리합니다.

```
홈(그리드)  ── 명령 ──▶  LLM  ──▶  새 앱 타일 생성
   │                                   (NAME·ICON·HTML·WIKI)
   └─ 타일 탭 ──▶  앱 페이지(자체 WebView, 고유 origin)
                       └─ 명령 ──▶ LLM ──▶ 이 앱만 수정 + 앱별 undo
```

- **두뇌**: 외부 LLM API (사용자가 키 입력) — OpenAI / Anthropic / Gemini / Groq / NVIDIA NIM.
- **앱별 격리**: 각 앱은 고유 origin(`https://a<id>.localhost/`)으로 로드 → `localStorage`가
  앱마다 독립 영속(에뮬레이터에서 카운터 A=3, B=0 으로 격리 검증됨).
- **영속**: 앱 본문(HTML·위키)은 앱별 JSON 파일(`<문서>/onthefly/apps/<id>.json`) + 메타 인덱스
  (`index.json`)에 원자적 저장. API Key는 **시큐어 영역**(Android Keystore / iOS Keychain).

## 프로젝트 구조

```
lib/
  main.dart                 진입점: prefs/시큐어/앱 저장소 초기화
  app.dart                  MaterialApp + 라이트/다크 자동 테마 + 홈
  constants.dart            공급자/페르소나/하네스/저장키/originFor/슬러그
  theme/app_theme.dart      Material 3 라이트·다크 테마
  models/
    settings.dart           설정 모델(키 제외 prefs 직렬화)
    feature_app.dart        FeatureApp + AppMeta(인덱스 항목) + JSON
    parsed_response.dart    LLM 응답 파싱 결과(type/name/icon/message/wiki/html)
  services/
    secure_store.dart       API Key 시큐어 저장(flutter_secure_storage)
    settings_repository.dart 설정 로드/저장 + 평문→시큐어 키 마이그레이션
    app_repository.dart     앱 파일 CRUD + 인덱스 + 레거시 마이그레이션
    llm_client.dart         공급자 5종 분기 호출(callLlm)
    response_parser.dart    구분자 파싱(parseResponse) + 코드펜스 제거
  screens/
    home_screen.dart        런처 그리드 + 생성 명령 + 예시 앱
    app_view_screen.dart    앱 전용 WebView + 수정 명령 + undo + 삭제
    settings_screen.dart    공급자/모델/키/페르소나/하네스/확인모드
    wiki_screen.dart        앱별 위키(읽기 전용)
  widgets/                  app_tile / command_bar / plan_banner / busy_overlay
```

## 기술 스택

- Flutter (stable). 패키지: `webview_flutter`, `http`, `shared_preferences`,
  `flutter_secure_storage`, `path_provider`.

## 실행

```bash
flutter pub get
flutter run            # 기기/에뮬레이터에서 실행
```

1. 우측 상단 **설정(⚙)** → 공급자 선택 → **API Key** 입력 → 저장. (키는 시큐어 영역 저장)
2. 홈 입력창에 `메모장 만들어줘` → 새 앱 타일 생성.
3. 타일 탭 → 앱 페이지. 거기서 `다크모드 추가`처럼 입력하면 그 앱만 수정.
4. API Key 없이도 **"예시 앱 추가"**로 그리드/페이지/격리 동작을 둘러볼 수 있습니다.

---

## 보안 — API Key

API Key는 **기기 보안 영역**에 저장됩니다(Android: Keystore 기반 암호화, iOS: Keychain).
기존 버전의 평문(`shared_preferences`) 키가 있으면 첫 실행 시 시큐어 영역으로 **1회 이전**하고
평문을 삭제합니다(쓰기 실패 시 평문 보존 후 다음 실행 재시도 — 키 유실 방지).

> 그래도 단말에 키를 두는 모델이므로, 다중 사용자/공개 배포 시에는 **백엔드 프록시**로
> 키를 서버에 두는 방식을 권장합니다.

## MVP 배포

```bash
flutter build apk --release                  # 배포용(전 ABI) APK
flutter build apk --release --split-per-abi  # ABI별 APK (arm64-v8a 권장: 실기기)
```

- 산출물: `build/app/outputs/flutter-apk/app-release.apk`
  (또는 `app-arm64-v8a-release.apk`).
- **서명**: 현재 release 는 편의상 debug 키로 서명됩니다(`android/app/build.gradle.kts`).
  스토어 배포 시 본인 keystore 로 교체하세요(키스토어/비밀번호는 커밋 금지).

### 플랫폼 설정

- **Android**: `INTERNET` 권한 + `minSdk 21`(webview_flutter 요건) 구성됨. WebView DOM storage 기본 활성.
- **iOS**: WKWebView 기반. 모든 공급자 엔드포인트가 HTTPS, `baseUrl`도 https 이므로 ATS 예외 불필요.
  **단, `flutter_secure_storage`(Keychain)를 위해 Xcode에서 Runner 타깃에 "Keychain Sharing" 기능
  (또는 `Runner.entitlements`의 `keychain-access-groups`)을 추가**해야 합니다. (현재 Windows 호스트
  기준 Android 가 실행 검증 타깃입니다.)

---

## 응답 형식 (LLM이 따르고, 앱이 그대로 파싱)

구분자 섹션들로만 구성됩니다(코드펜스 금지). 호스트가 그리드+뒤로가기를 제공하므로
모델은 **앱 간 내비게이션을 만들지 않고** 하나의 독립 미니앱만 생성/수정합니다.

```
<<<TYPE>>>    plan | build
<<<NAME>>>    (생성) 한글 앱 이름      [수정 시 선택]
<<<ICON>>>    (생성) 이모지 1개        [수정 시 선택]
<<<MESSAGE>>> (한국어) 계획 질문 또는 변경 요약
<<<WIKI>>>    (build) 이 앱의 위키 전체(Markdown)
<<<HTML>>>    (build) 이 앱 완성형 자체 포함 HTML
```

- `plan` → 메시지 표시 후 대기(진행/취소). `build` → 적용(생성/수정) + undo 스택 push.
- **변경 전 확인(plan 먼저)** 토글 ON이면 항상 plan 먼저 — 앱 코드에서도 강제(모델 무시 방지).

## 설정 항목 (영속)

| 항목 | 설명 |
|---|---|
| 공급자 | 5종. 바꾸면 모델이 기본값으로 자동 설정. |
| 모델명 | 자유 편집. reasoning 모델(gpt-5.x/o-시리즈)은 `max_completion_tokens` 자동 분기. |
| API Key | 시큐어 영역 저장(obscure 입력). |
| Temperature / Max tokens | 0~1 슬라이더 / 토큰 한도. |
| 페르소나 | 프리셋 + 자유 편집(손대면 "커스텀"). |
| 변경 전 확인 | plan 먼저 토글(기본 OFF). |
| 고급 — 하네스 | 규칙층 편집(비우면 기본 하네스). |

## 테스트 / 검증

```bash
flutter analyze   # 정적 분석 (이슈 없음)
flutter test      # 파서/마이그레이션/저장소 단위 테스트 (22 통과)
```

에뮬레이터 실기 검증: 런처 그리드·페이지 이동·**origin 격리(앱별 localStorage 독립)**·
시큐어 키 저장·라이트/다크 자동 테마·릴리스 APK 설치·구동 확인.

## 다음 단계 (범위 밖)

- 실제 STT(`speech_to_text`).
- 그리드 드래그 재정렬 UI(저장소 `reorder` 는 구현됨).
- API Key 백엔드 프록시, iOS 빌드/서명 자동화.
