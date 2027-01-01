import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// Shows a standing car as standing: many receivers report a few km/h while the
/// position does not move. Below [stands] the speed is 0, and it counts again
/// from [drives] on, so that a crawl in a jam stays visible and nothing flickers.
/// A slow speed is believed only if the place changes with it.
class StandStill {
  /// m/s: 3 and 5 km/h; up to [slow] (8 km/h) the place is asked as well.
  static const stands = 3 / 3.6, drives = 5 / 3.6, slow = 8 / 3.6;

  /// Looked at so far back, and at least so much of the way must show.
  static const _back = Duration(seconds: 4), _least = Duration(seconds: 3);
  static const _share = 0.35;

  final _fixes = <({DateTime at, LatLng place})>[];
  bool _still = false;

  /// The fix with the speed 0 while the car stands, or [fix] itself.
  Position check(Position fix) {
    final at = fix.timestamp, place = LatLng(fix.latitude, fix.longitude);
    _fixes
      ..removeWhere((f) => at.difference(f.at) > _back || f.at.isAfter(at))
      ..add((at: at, place: place));
    _still = fix.speed < (_still ? drives : stands) || (fix.speed < slow && _stuck(at, place, fix.speed));
    return _still && fix.speed > 0 ? Position.fromMap({...fix.toJson(), 'speed': 0.0}) : fix;
  }

  bool _stuck(DateTime at, LatLng place, double speed) {
    final first = _fixes.first, time = at.difference(first.at);
    if (time < _least) return false;
    return distanceMeters(first.place, place) < speed * time.inMilliseconds / 1000 * _share;
  }
}
