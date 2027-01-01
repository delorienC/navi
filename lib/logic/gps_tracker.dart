import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../services/location_service.dart';
import 'course_check.dart';
import 'stand_still.dart';

/// Access to the GPS: asks for permission, listens to the fixes and warns
/// when none arrives for a while while navigating, e.g. in a tunnel.
class GpsTracker {
  static const silenceLimit = Duration(seconds: 10);

  final LocationService _location;
  final void Function(Position fix) onFix;
  final VoidCallback onChange;

  /// Navigating and not yet arrived: full accuracy, and a missing fix is a warning.
  final bool Function() fullAccuracy;

  /// The simulation has priority over the real GPS.
  final bool Function() simulating;
  final bool Function() hasPosition;

  final _course = CourseCheck();
  final _stand = StandStill();
  StreamSubscription<Position>? _sub;
  Timer? _timer;
  bool _disposed = false;

  LocationAccess? access;

  /// No fix for [silenceLimit], or the GPS reported an error.
  bool lost = false;

  GpsTracker(
    this._location, {
    required this.onFix,
    required this.onChange,
    required this.fullAccuracy,
    required this.simulating,
    required this.hasPosition,
  });

  Future<void> start() async {
    LocationAccess granted;
    try {
      granted = await _location.ensureAccess();
    } catch (_) {
      // taken as refused: the driver is shown how to allow it
      granted = LocationAccess.denied;
    }
    if (_disposed) return;
    access = granted;
    onChange();
    if (granted != LocationAccess.granted) return;

    final last = await _location.lastKnown();
    if (last != null && !hasPosition()) onFix(last);
    subscribe();
  }

  /// Listens again, with the accuracy that fits the state now.
  void subscribe() {
    _sub?.cancel();
    _sub = _location.positions(navigating: fullAccuracy()).listen((p) {
      if (!simulating()) onFix(_stand.check(_course.check(p)));
    }, onError: _onError);
  }

  Future<void> _onError(Object error) async {
    _lose(); // the next fix takes the warning away again
    // Android answers like this, too, when "Location Accuracy" was declined.
    if (error is LocationServiceDisabledException && await _location.fallBackToPlainGps()) {
      if (!_disposed) subscribe();
    }
  }

  void _lose() {
    if (_disposed || !fullAccuracy() || simulating()) return;
    lost = true;
    onChange();
  }

  /// Call for every fix: the warning goes away and the timer starts again.
  void watch() {
    lost = false;
    _timer?.cancel();
    if (fullAccuracy()) _timer = Timer(silenceLimit, _lose);
  }

  void stopWatching() {
    _timer?.cancel();
    lost = false;
  }

  Future<void> openSettings() async {
    await _location.openSettings();
    await start();
  }

  Future<void> openAppSettings() => _location.openAppSettings();

  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _timer?.cancel();
  }
}
