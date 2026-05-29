// 공용 명령 입력바 — 마이크(자리표시자) + 입력창 + 전송. 홈/앱 화면 공용.

import 'package:flutter/material.dart';

class CommandBar extends StatefulWidget {
  final bool busy;
  final String hintText;
  final ValueChanged<String> onSubmit;
  final VoidCallback? onMic;

  const CommandBar({
    super.key,
    required this.onSubmit,
    this.busy = false,
    this.hintText = '',
    this.onMic,
  });

  @override
  State<CommandBar> createState() => _CommandBarState();
}

class _CommandBarState extends State<CommandBar> {
  final TextEditingController _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _submit() {
    final t = _c.text.trim();
    if (t.isEmpty || widget.busy) return;
    _c.clear();
    widget.onSubmit(t);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              IconButton(
                tooltip: '음성 입력 (STT)',
                onPressed: widget.onMic,
                icon: const Icon(Icons.mic_none),
              ),
              Expanded(
                child: TextField(
                  controller: _c,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  enabled: !widget.busy,
                  onSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    hintText: widget.hintText,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(
                tooltip: '전송',
                onPressed: widget.busy ? null : _submit,
                icon: widget.busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
