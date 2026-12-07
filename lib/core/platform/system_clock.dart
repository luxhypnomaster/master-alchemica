import 'dart:async';
import '../contracts.dart';

final class SystemDemoClock implements DemoClock {
  final Stopwatch _watch = Stopwatch()..start();
  @override
  Duration now() => _watch.elapsed;
  @override
  CancelHandle schedule(Duration delay, void Function() callback) =>
      _TimerHandle(Timer(delay.isNegative ? Duration.zero : delay, callback));
}

final class _TimerHandle implements CancelHandle {
  _TimerHandle(this._timer);
  final Timer _timer;
  @override
  void cancel() => _timer.cancel();
}
