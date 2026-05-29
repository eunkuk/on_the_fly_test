// 공용 계획(plan) 배너 — 메시지 + (선택)답변 입력 + [취소]/[진행].
// onAnswer 가 주어지면 계획의 질문에 답해 대화를 이어갈 수 있다.

import 'package:flutter/material.dart';

class PlanBanner extends StatefulWidget {
  final String message;
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback onProceed;
  final ValueChanged<String>? onAnswer;

  const PlanBanner({
    super.key,
    required this.message,
    required this.onCancel,
    required this.onProceed,
    this.busy = false,
    this.onAnswer,
  });

  @override
  State<PlanBanner> createState() => _PlanBannerState();
}

class _PlanBannerState extends State<PlanBanner> {
  final TextEditingController _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submitAnswer() {
    final t = _c.text.trim();
    if (t.isEmpty || widget.busy) return;
    _c.clear();
    widget.onAnswer?.call(t);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.secondaryContainer,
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
              child: SingleChildScrollView(child: Text(widget.message)),
            ),
            if (widget.onAnswer != null) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _c,
                      minLines: 1,
                      maxLines: 3,
                      enabled: !widget.busy,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _submitAnswer(),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: '질문에 답하거나 추가 요청…',
                        filled: true,
                        fillColor: cs.surface,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: widget.busy ? null : _submitAnswer,
                    child: const Text('답변'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: widget.busy ? null : widget.onCancel,
                  child: const Text('취소'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: widget.busy ? null : widget.onProceed,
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
