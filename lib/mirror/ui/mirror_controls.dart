import 'package:flutter/material.dart';
import '../../core/contracts.dart';
import '../domain/attempt_controller.dart';

class MirrorControls extends StatelessWidget {
  const MirrorControls({super.key, required this.controller});
  final MirrorController controller;

  Future<void> _confirmReset(BuildContext context) async {
    final token = controller.sceneToken;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Сброс демонстрационных данных'),
        content: const Text('Удалить только локальную учебную сигилу?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(context, true),
              child: const Text('Сбросить')),
        ],
      ),
    );
    if (confirmed == true && controller.sceneToken == token) {
      controller.resetConfirmed();
    }
  }

  String get _status {
    final c = controller;
    if (c.busy) return c.feedback.isNotEmpty
        ? c.feedback : 'Проверка локальных данных…';
    if (!(c.geometry?.enabled ?? false)) return 'Увеличьте область или поверните экран';
    if (c.feedback.isNotEmpty) return c.feedback;
    if (c.enrollment == EnrollmentStep.first) return 'Учебная сигила';
    if (c.enrollment == EnrollmentStep.confirm) return 'Повторите сигилу';
    if (c.storeStatus == DemoStoreStatus.absent) return 'Нет учебной сигилы';
    if (c.storeStatus != DemoStoreStatus.valid) return 'Хранилище недоступно';
    return 'DEMO · Нарисуйте сигилу';
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    // Scroll instead of shrinking tap targets; status remains screen-reader live.
    return ColoredBox(
      color: const Color(0xFF080809),
      child: Row(children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(_status, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ),
          ),
        ),
        Flexible(
          flex: 2,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (c.canRegister || c.storeStatus == DemoStoreStatus.absent &&
                  c.enrollment == EnrollmentStep.none)
                TextButton(
                  onPressed: c.canRegister ? c.beginEnrollment : null,
                  child: const Text('Создать демо-сигилу'),
                )
              else ...[
                TextButton(onPressed: c.canFinish ? c.finish : null,
                    child: const Text('Готово')),
                TextButton(onPressed: c.canClear ? c.clearAttempt : null,
                    child: const Text('Очистить')),
              ],
              if (c.enrollment != EnrollmentStep.none)
                TextButton(onPressed: c.interactive ? c.cancelEnrollment : null,
                    child: const Text('Отмена')),
              if (c.canReset)
                TextButton(onPressed: () => _confirmReset(context),
                    child: const Text('Сброс демонстрационных данных')),
            ]),
          ),
        ),
      ]),
    );
  }
}
