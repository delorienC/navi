import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/speed_way.dart';
import 'own_road.dart';
import 'way_ahead.dart';

/// Tells which signs stand on an exit or another slip road beside the way of the car:
/// they are only for those who drive there.
class SlipSigns {
  /// A sign this close to the slip road (m), put in while driving along it, give or take
  /// (degrees), is one of it.
  static const _on = 15.0, _gap = 30.0;

  /// The way of the car is at least this much farther from the sign (m). Less may be the
  /// inaccuracy of the GPS: then the sign shows.
  static const _farther = 8.0;

  List<SpeedWay> _roads = const [];

  /// The roads around the car.
  void take(Iterable<SpeedWay> ways) => _roads = [
    for (final w in ways)
      if (w.isSlipRoad && w.points.length > 1) w,
  ];

  /// Whether the sign at [at], seen when driving [bearing], is for a slip road that is
  /// not on [way].
  bool elsewhere(LatLng at, double bearing, WayAhead way) {
    final own = way.offset(at);
    if (own <= OwnRoad.lanes) return false;
    return _roads.any((w) {
      final off = _offset(w, at, bearing);
      return off <= _on && own >= off + _farther;
    });
  }

  static double _offset(SpeedWay w, LatLng at, double bearing) {
    double of(double course) => projectOnLine(at, w.points, w.cumulative, heading: course, maxHeadingGap: _gap).offset;
    final back = (bearing + 180) % 360;
    return switch (w.direction) {
      WayDirection.forward => of(bearing),
      WayDirection.backward => of(back),
      WayDirection.both => [of(bearing), of(back)].reduce((a, b) => a < b ? a : b),
    };
  }
}
