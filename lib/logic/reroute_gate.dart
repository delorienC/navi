/// Decides when a new route may be asked for. After each failure the wait
/// doubles (8, 16, 32 s) so a dead connection is not asked every few seconds,
/// and the spoken notice comes once per time off the route.
class RerouteGate {
  static const _waits = [Duration(seconds: 8), Duration(seconds: 16), Duration(seconds: 32)];

  int _failures = 0;
  DateTime? _nextAt;
  bool _announced = false;

  bool get failed => _failures > 0;

  bool allowed(DateTime now) => _nextAt == null || !now.isBefore(_nextAt!);

  void begin(DateTime now) =>
      _nextAt = now.add(_waits[_failures < _waits.length ? _failures : _waits.length - 1]);

  /// The next try need not wait.
  void open() => _nextAt = null;

  void fail() => _failures++;

  /// True the first time it is asked after a [reset].
  bool takeAnnouncement() {
    if (_announced) return false;
    return _announced = true;
  }

  /// Back on the route, or a new route was found.
  void reset() {
    _failures = 0;
    _announced = false;
  }
}
