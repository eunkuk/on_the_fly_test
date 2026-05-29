// 위키 화면 (읽기 전용).

import 'package:flutter/material.dart';

class WikiScreen extends StatelessWidget {
  final String wiki;
  const WikiScreen({super.key, required this.wiki});

  @override
  Widget build(BuildContext context) {
    final empty = wiki.trim().isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('프로젝트 위키')),
      body: empty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  '아직 위키가 없습니다.\n첫 기능을 빌드하면 위키가 생성됩니다.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                wiki,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
    );
  }
}
