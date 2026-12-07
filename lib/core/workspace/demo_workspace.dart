import 'package:flutter/material.dart';

class DemoWorkspace extends StatelessWidget {
  const DemoWorkspace({super.key, required this.onRelock,
    required this.expanded, required this.fallback});
  final VoidCallback onRelock;
  final bool expanded, fallback;

  @override
  Widget build(BuildContext context) => Align(
    alignment: expanded ? Alignment.centerRight : Alignment.bottomCenter,
    child: Material(
      color: const Color(0xE6202020),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('DEMO — рабочая оболочка', textAlign: TextAlign.center),
            if (fallback) const Text('Статическое раскрытие DEMO',
                textAlign: TextAlign.center),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onRelock,
              child: const Text('Заблокировать'),
            ),
          ]),
        ),
      ),
    ),
  );
}
