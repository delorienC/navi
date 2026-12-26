import 'dart:async';

/// Brings the map back to the car by itself while driving, some seconds after
/// the driver moved or zoomed it for the last time (times by Susi).
class BackToMe {
  /// The drive view is on; while planning the map stays where it is.
  final bool Function() driving;
  final bool Function() following;

  /// A menu, sheet or dialog is open: the time does not run.
  final bool Function() busy;
  final void Function() onBack;
  BackToMe({required this.driving, required this.following, required this.busy, required this.onBack});

  static const after = Duration(seconds: 8);

  /// The whole route is looked at for longer.
  static const afterOverview = Duration(seconds: 30);

  Timer? _timer;
  int _fingers = 0, _idle = 0;
  Duration _wait = after;

  /// The driver moved the map (or asked for the [overview]): the time begins
  /// anew. To be called before the map stops following.
  void left({bool overview = false}) {
    if (overview) {
      _wait = afterOverview;
    } else if (_timer == null || following()) {
      _wait = after;
    }
    _idle = 0;
    if (driving()) _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _second());
  }

  void fingerDown() {
    _fingers++;
    _idle = 0;
  }

  void fingerUp() {
    if (_fingers > 0) _fingers--;
  }

  void _second() {
    if (!driving() || following()) return dispose();
    if (busy() || _fingers > 0) {
      _idle = 0;
    } else if (++_idle >= _wait.inSeconds) {
      dispose();
      onBack();
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}
