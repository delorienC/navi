import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'way_ahead.dart';

/// Where the car is on its road: [at], and [rest], the road in front of it.
typedef RoadPlace = ({LatLng at, List<LatLng> rest, double course});

/// The road a car without a destination is on. One fix beside it or an arrow that points
/// aside is a weakness of the GPS: the car stays on its road until [leaves] fixes in a
/// row say otherwise.
class OwnRoad {
  static const leaves = 3;

  /// This close to the middle of the road (m) the car is on it, also in its last lane.
  static const lanes = 12.0;

  /// A fix farther away (m) tells nothing about where on the road the car is.
  static const _jump = 60.0;

  /// The arrow points along the road, give or take (degrees).
  static const _along = 60.0;

  List<LatLng> _line = const [];
  List<double> _lengths = const [];
  RoadPlace? _place;
  int _beside = 0;

  bool get known => _line.length > 1;

  /// So many fixes in a row were not on the road.
  int get fixesBeside => _beside;

  /// Enough of them: the car may have taken another road.
  bool get leaving => _beside >= leaves;

  List<LatLng> get line => _line;

  void clear() => take(const []);

  void take(List<LatLng> line) {
    _line = line;
    _lengths = cumulativeDistances(line);
    _place = null;
    _beside = 0;
  }

  /// One fix; null if the car is not on the road any more or at its known end.
  RoadPlace? feed(LatLng me, double heading) {
    if (!known) return null;
    final p = projectOnLine(me, _line, _lengths);
    if (_lengths.last - p.along < 5) {
      _beside = 0;
      return _place = null;
    }
    final here = pointAlong(_line, _lengths, p.along), next = pointAlong(_line, _lengths, p.along + 15);
    final course = bearingDegrees(here, next), fits = angleBetween(course, heading) <= _along;
    _beside = fits && p.offset <= lanes ? 0 : _beside + 1;
    if (p.offset > (leaving ? WayAhead.beside : _jump)) return leaving ? _place = null : _place;
    return _place = (
      at: here,
      course: course,
      rest: [
        for (var i = 0; i < _line.length; i++)
          if (_lengths[i] > p.along + 1) _line[i],
      ],
    );
  }

  /// Whether the road [found] at [me] is the one the car has taken, and not only one
  /// beside its own.
  bool yieldsTo(List<LatLng> found, LatLng me, double heading) {
    if (!known) return true;
    final own = projectOnLine(me, _line, _lengths), other = projectOnLine(me, found, cumulativeDistances(found));
    if (_lengths.last - own.along < 5) return true;
    final ahead = pointAlong(_line, _lengths, own.along + 15);
    final fits = angleBetween(bearingDegrees(own.point, ahead), heading) <= _along;
    if (!fits || own.offset > WayAhead.beside) return other.offset <= own.offset + 1;
    return other.offset <= own.offset / 2;
  }
}
