/// Free drive: driving by car without a destination. Limits, own signs, town
/// borders and warnings work as in a navigation. It begins by itself when the
/// car drives, it does not end at a traffic light, and it ends after a long
/// stop, with the end button or when a navigation starts.
class FreeDrive {
  static const startKmh = 15.0;
  static const startAfter = Duration(seconds: 10);
  static const stopKmh = 5.0;
  static const stopAfter = Duration(minutes: 3);

  /// After the end button the car must stand this long before it begins again.
  static const restAfterEnd = Duration(minutes: 1);

  bool _on = false;
  bool _needsRest = false;
  Duration _fast = Duration.zero;
  DateTime? _slowSince;
  DateTime? _last;

  bool get active => _on;

  /// One fix. Returns true when the free drive began, false when it ended,
  /// null when nothing changed.
  bool? update({
    required double speedMs,
    required DateTime now,
    required bool car,
    required bool navigating,
  }) {
    final dt = _last == null ? Duration.zero : now.difference(_last!);
    _last = now;
    final kmh = speedMs * 3.6;
    if (!car || navigating) {
      _fast = Duration.zero;
      _slowSince = null;
      _needsRest = false;
      return _off();
    }
    if (_on) {
      if (kmh >= stopKmh) {
        _slowSince = null;
      } else {
        _slowSince ??= now;
        if (now.difference(_slowSince!) >= stopAfter) return _off();
      }
      return null;
    }
    if (_needsRest) {
      if (kmh >= stopKmh) {
        _slowSince = null;
      } else {
        _slowSince ??= now;
        if (now.difference(_slowSince!) >= restAfterEnd) {
          _needsRest = false;
          _slowSince = null;
        }
      }
      return null;
    }
    if (kmh < stopKmh) {
      _fast = Duration.zero;
    } else if (kmh >= startKmh) {
      _fast += dt > const Duration(seconds: 3) ? const Duration(seconds: 3) : dt;
      if (_fast >= startAfter) {
        _on = true;
        _slowSince = null;
        return true;
      }
    }
    return null;
  }

  /// The end button: ends without asking; it begins again only after a rest.
  void end() {
    _on = false;
    _needsRest = true;
    _slowSince = null;
    _fast = Duration.zero;
  }

  /// A navigation just ended and the car goes on: no waiting for the next start.
  void afterNavigation() => _fast = startAfter;

  /// The free drive goes on after a search for a place to park.
  void resume() {
    _on = true;
    _slowSince = null;
  }

  bool? _off() {
    if (!_on) return null;
    _on = false;
    return false;
  }
}
