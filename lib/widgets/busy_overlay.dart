// 공용 로딩 오버레이 — Stack 의 마지막 자식으로 배치.

import 'package:flutter/material.dart';

class BusyOverlay extends StatelessWidget {
  final bool show;
  final String? label;
  const BusyOverlay({super.key, required this.show, this.label});

  @override
  Widget build(BuildContext context) {
    if (!show) return const SizedBox.shrink();
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.06),
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  if (label != null) ...[
                    const SizedBox(height: 12),
                    Text(label!),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
