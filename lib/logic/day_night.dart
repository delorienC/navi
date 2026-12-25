import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/sun.dart';
import 'map_view.dart';

/// Whether the map is dark now. By itself it is dark from sunset to sunrise
/// where the phone is; the change comes at once and also during a drive.
class DayNight extends ValueNotifier<bool> {
  /// The clock; tests set their own, so they do not depend on the hour.
  static DateTime Function() clock = DateTime.now;
  static const _look = Duration(seconds: 20);

  /// Until a position is known. In Germany the sun sets there within about
  /// half an hour of anywhere else.
  static const _middle = LatLng(51.1657, 10.4515);

  late final Timer _timer;
  NightMap _choice = NightMap.automatic;
  LatLng? _at;

  DayNight() : super(false) {
    _check();
    _timer = Timer.periodic(_look, (_) => _check());
  }

  set choice(NightMap choice) {
    _choice = choice;
    _check();
  }

  /// Where the phone is; without a position the last one stays.
  set at(LatLng? at) {
    if (at == null) return;
    final first = _at == null;
    _at = at;
    if (first) _check(); // later the next look is soon enough
  }

  /// When it changes by itself the next time, and to what.
  ({bool dark, DateTime at})? get next {
    final now = clock(), sun = nextSun(now, now.add(const Duration(days: 1)), _at ?? _middle);
    return sun == null ? null : (dark: !sun.rise, at: sun.at.toLocal());
  }

  void _check() => value = switch (_choice) {
        NightMap.always => true,
        NightMap.never => false,
        NightMap.automatic => sunAt(clock(), _at ?? _middle).height <= sunEdge,
      };

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}
