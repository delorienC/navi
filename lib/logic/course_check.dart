import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// Checks the course the GPS reports against the way the fixes really move.
/// Some receivers (and the emulator) report 0 degrees, i.e. north, while the
/// car goes south; then the route is never matched and the route is computed
/// again and again. The course between two fixes at least [step] metres apart
/// wins when the reported one is off by more than [tolerance] degrees.
class CourseCheck {
  static const step = 10.0;
  static const tolerance = 45.0;

  LatLng? _last;
  double? _moved;

  /// The fix with a corrected heading, or [fix] itself when it is fine.
  Position check(Position fix) {
    final here = LatLng(fix.latitude, fix.longitude);
    final last = _last;
    if (last == null) {
      _last = here;
    } else if (distanceMeters(last, here) >= step) {
      _moved = bearingDegrees(last, here);
      _last = here;
    }
    final moved = _moved;
    if (moved == null || fix.speed <= 1.0) return fix;
    if (fix.heading >= 0 && angleBetween(fix.heading, moved) <= tolerance) return fix;
    return Position.fromMap({...fix.toJson(), 'heading': moved});
  }
}
