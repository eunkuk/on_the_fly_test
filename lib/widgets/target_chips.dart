// 편집 타깃 칩 — 자동(추천) / 전체 / 섹션별. 섹션 단위 편집으로 토큰 절감.

import 'package:flutter/material.dart';

class TargetChips extends StatelessWidget {
  final List<String> ids; // 레지스트리 feature id 들
  final String selected; // 'auto' | 'full' | <section id>
  final ValueChanged<String> onSelected;

  const TargetChips({
    super.key,
    required this.ids,
    required this.selected,
    required this.onSelected,
  });

  String _label(String id) {
    switch (id) {
      case 'auto':
        return '자동';
      case 'full':
        return '전체';
      case '_theme':
        return '테마';
      case '_shell':
        return '셸';
      default:
        return id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = <String>['auto', 'full', ...ids];
    final sel = items.contains(selected) ? selected : 'auto';
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        children: [
          const Padding(
            padding: EdgeInsets.only(right: 8, left: 2),
            child: Center(child: Text('수정 대상', style: TextStyle(fontSize: 12))),
          ),
          for (final id in items)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text(_label(id)),
                selected: sel == id,
                onSelected: (_) => onSelected(id),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}
