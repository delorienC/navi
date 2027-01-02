import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'route_strip.dart';

/// How far from a saved entry (m) the same said again still means that one: it
/// is a confirmation, no second entry. Fast cars pass more way while speaking.
double repeatWithin(double speedMs) => speedMs < 17 ? 50 : 50 + 2 * speedMs;

/// The way the car takes: the route, or without one the road that probably
/// goes on. Tells which signs and hints stand on it in the direction of travel;
/// what lies beside it, on crossing roads or on the other side of the road
/// does not concern the driver.
class WayAhead {
  /// A place this close to the line lies on it (m).
  static const beside = 25.0;

  /// A sign that points up to this far away from the way belongs to it (degrees).
  static const sameWay = 50.0;

  /// Passed signs stay this far (m).
  static const behind = 200.0;

  final List<LatLng> line;
  final List<double> _lengths;
  final RouteStrip _strip;

  factory WayAhead(List<LatLng> line, [List<double>? lengths]) =>
      WayAhead._(line, lengths ?? cumulativeDistances(line));

  WayAhead._(this.line, this._lengths)
    : _strip = RouteStrip(line, _lengths, 0, 111195e-5 * math.cos(line.first.latitudeInRad));

  /// Length of the line, and the place on it after [m] metres.
  double get length => _lengths.last;
  LatLng pointAt(double m) => pointAlong(line, _lengths, m);

  /// How far (m) [at] is from the line.
  double offset(LatLng at) => projectOnLine(at, line, _lengths).offset;

  /// Metres along the line of a sign at [at] seen when driving [bearing] (null:
  /// unknown); null if it does not stand on this way in this direction, give or take [turn] degrees.
  double? along(LatLng at, double? bearing, {double within = beside, double turn = sameWay}) {
    bool leads(double m) {
      final a = pointAlong(line, _lengths, math.max(0, m - 10)), b = pointAlong(line, _lengths, m + 10);
      return distanceMeters(a, b) < 1 || angleBetween(bearing!, bearingDegrees(a, b)) <= turn;
    }

    return _strip.along(
      (at.latitude * 1e5).round(),
      (at.longitude * 1e5).round(),
      within: within,
      fits: bearing == null ? null : leads,
    );
  }
}
