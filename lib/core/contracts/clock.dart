abstract interface class CancelHandle {
  void cancel();
}

abstract interface class DemoClock {
  Duration now();
  CancelHandle schedule(Duration delay, void Function() callback);
}
