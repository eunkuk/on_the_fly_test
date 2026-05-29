// 독립 "앱" 모델 — 홈 그리드의 한 타일이자 자체 포함 미니앱.
//
// 각 앱은 자체 HTML 문서 + 위키(앱별 메모리)를 가지며, 앱별 origin 으로
// localStorage 가 격리된다(origin 파생은 constants.originFor 참고).

class FeatureApp {
  final String id;
  String name;
  String icon; // 단일 이모지
  String html;
  String wiki;
  final DateTime createdAt;
  DateTime updatedAt;

  FeatureApp({
    required this.id,
    required this.name,
    required this.icon,
    required this.html,
    required this.wiki,
    required this.createdAt,
    required this.updatedAt,
  });

  /// 본문 없는 인덱스 항목(그리드 렌더용).
  AppMeta get meta => AppMeta(
        id: id,
        name: name,
        icon: icon,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  FeatureApp copyWith({
    String? name,
    String? icon,
    String? html,
    String? wiki,
    DateTime? updatedAt,
  }) =>
      FeatureApp(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        html: html ?? this.html,
        wiki: wiki ?? this.wiki,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'html': html,
        'wiki': wiki,
        'createdAt': createdAt.millisecondsSinceEpoch,
        'updatedAt': updatedAt.millisecondsSinceEpoch,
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
      );
}

/// 인덱스(index.json) 항목 — 본문(html/wiki) 없이 메타데이터만.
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
