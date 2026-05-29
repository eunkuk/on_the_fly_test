// 독립 "앱" 모델 — 홈 그리드의 한 타일이자 자체 포함 미니앱.
//
// 각 앱은 자체 HTML 문서 + 위키(앱별 메모리) + 버전 히스토리를 가지며,
// 앱별 origin 으로 localStorage 가 격리된다(origin 파생은 constants.originFor 참고).

import '../constants.dart';

/// 과거 버전 스냅샷(코드/위키/이름/아이콘 + 저장 시각).
class AppVersion {
  final String html;
  final String wiki;
  final String name;
  final String icon;
  final DateTime savedAt;

  const AppVersion({
    required this.html,
    required this.wiki,
    required this.name,
    required this.icon,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
        'html': html,
        'wiki': wiki,
        'name': name,
        'icon': icon,
        'savedAt': savedAt.millisecondsSinceEpoch,
      };

  factory AppVersion.fromJson(Map<String, dynamic> j) => AppVersion(
        html: (j['html'] ?? '') as String,
        wiki: (j['wiki'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        icon: (j['icon'] ?? '📦') as String,
        savedAt:
            DateTime.fromMillisecondsSinceEpoch((j['savedAt'] ?? 0) as int),
      );
}

class FeatureApp {
  final String id;
  String name;
  String icon; // 단일 이모지
  String html;
  String wiki;
  final DateTime createdAt;
  DateTime updatedAt;

  /// 최신순 버전 히스토리(가장 최근에 교체된 직전 상태가 index 0).
  final List<AppVersion> history;

  FeatureApp({
    required this.id,
    required this.name,
    required this.icon,
    required this.html,
    required this.wiki,
    required this.createdAt,
    required this.updatedAt,
    List<AppVersion>? history,
  }) : history = history ?? <AppVersion>[];

  /// 본문 없는 인덱스 항목(그리드 렌더용).
  AppMeta get meta => AppMeta(
        id: id,
        name: name,
        icon: icon,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  /// 현재 상태의 스냅샷.
  AppVersion snapshot() => AppVersion(
        html: html,
        wiki: wiki,
        name: name,
        icon: icon,
        savedAt: DateTime.now(),
      );

  /// 버전을 히스토리 맨 앞에 추가하고 상한을 넘으면 오래된 것을 절단.
  void pushVersion(AppVersion v, {int max = kMaxVersions}) {
    history.insert(0, v);
    if (history.length > max) {
      history.removeRange(max, history.length);
    }
  }

  FeatureApp copyWith({
    String? name,
    String? icon,
    String? html,
    String? wiki,
    DateTime? updatedAt,
    List<AppVersion>? history,
  }) =>
      FeatureApp(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        html: html ?? this.html,
        wiki: wiki ?? this.wiki,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        history: history ?? this.history,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'html': html,
        'wiki': wiki,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
        'history': history.map((v) => v.toJson()).toList(),
      };

  factory FeatureApp.fromJson(Map<String, dynamic> j) => FeatureApp(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        icon: (j['icon'] ?? '📦') as String,
        html: (j['html'] ?? '') as String,
        wiki: (j['wiki'] ?? '') as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch((j['createdAt'] ?? 0) as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch((j['updatedAt'] ?? 0) as int),
        history: ((j['history'] as List?) ?? const [])
            .map((m) => AppVersion.fromJson(Map<String, dynamic>.from(m as Map)))
            .toList(),
      );
}

/// 인덱스(index.json) 항목 — 본문(html/wiki/history) 없이 메타데이터만.
class AppMeta {
  final String id;
  final String name;
  final String icon;
  final DateTime createdAt;
  final DateTime updatedAt;

  const AppMeta({
    required this.id,
    required this.name,
    required this.icon,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory AppMeta.fromJson(Map<String, dynamic> j) => AppMeta(
        id: j['id'] as String,
        name: (j['name'] ?? '') as String,
        icon: (j['icon'] ?? '📦') as String,
        createdAt:
            DateTime.fromMillisecondsSinceEpoch((j['createdAt'] ?? 0) as int),
        updatedAt:
            DateTime.fromMillisecondsSinceEpoch((j['updatedAt'] ?? 0) as int),
      );
}
