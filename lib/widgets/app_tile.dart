// 홈 그리드의 앱 타일 — 이모지 + 한글 이름. 탭=열기, 롱프레스=이름변경/삭제.

import 'package:flutter/material.dart';

import '../models/feature_app.dart';

class AppTile extends StatelessWidget {
  final AppMeta meta;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const AppTile({
    super.key,
    required this.meta,
    required this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                meta.icon.isEmpty ? '📦' : meta.icon,
                style: const TextStyle(fontSize: 40),
              ),
              const SizedBox(height: 8),
              Text(
                meta.name.isEmpty ? '이름 없음' : meta.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
