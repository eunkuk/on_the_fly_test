// 공용 계획(plan) 배너 — 변경 전 확인 시 메시지 + [취소]/[진행].

import 'package:flutter/material.dart';

class PlanBanner extends StatelessWidget {
  final String message;
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback onProceed;

  const PlanBanner({
    super.key,
    required this.message,
    required this.onCancel,
    required this.onProceed,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.lightbulb_outline, size: 18),
                SizedBox(width: 6),
                Text('계획 제안', style: TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 6),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: SingleChildScrollView(child: Text(message)),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : onCancel,
                  child: const Text('취소'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: busy ? null : onProceed,
                  child: const Text('진행'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
