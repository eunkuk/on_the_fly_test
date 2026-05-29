// 버전 기록 — 앱별 과거 버전 목록 + 복원(비파괴).

import 'package:flutter/material.dart';

import '../models/feature_app.dart';

class VersionHistoryScreen extends StatelessWidget {
  final FeatureApp app;
  final Future<void> Function(AppVersion version) onRestore;

  const VersionHistoryScreen({
    super.key,
    required this.app,
    required this.onRestore,
  });

  String _fmt(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final history = app.history;
    return Scaffold(
      appBar: AppBar(title: Text('${app.name} · 버전 기록')),
      body: history.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '아직 저장된 이전 버전이 없습니다.\n앱을 수정하면 직전 버전이 여기 쌓입니다.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  color: cs.surfaceContainerHighest,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '복원은 코드(HTML)만 되돌립니다. 앱에 저장된 데이터(localStorage)는 그대로 유지됩니다.',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: history.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final v = history[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: cs.primaryContainer,
                          child: Text(v.icon.isEmpty ? '📦' : v.icon),
                        ),
                        title: Text(
                          '버전 ${history.length - i}'
                          '${v.name.isEmpty ? '' : ' · ${v.name}'}',
                        ),
                        subtitle: Text(_fmt(v.savedAt)),
                        trailing: FilledButton.tonal(
                          onPressed: () async {
                            await onRestore(v);
                            if (context.mounted) Navigator.pop(context);
                          },
                          child: const Text('복원'),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
