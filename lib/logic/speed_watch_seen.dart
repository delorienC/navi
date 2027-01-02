part of 'speed_watch.dart';

/// The limits the camera has read end with their road, see [SeenLimit].
extension SpeedWatchSeen on SpeedWatch {
  /// A slip road that begins this close (m) may be the one the car is taking.
  static const _begins = 60.0;

  /// True if the limit of the camera has ended at [pos], [metres] after the last fix.
  bool _seenEnds(RouteSpeedLimits limits, LatLng pos, double metres) {
    if (!own.active) _seen.clear();
    if (!_seen.drive(metres, slip: limits.slipRoad, map: _osm)) return false;
    _seen.clear();
    return _turnEnds(pos);
  }

  /// A turn does not end it: the car is on a slip road, and the limit goes on there.
  bool get _seenStays => _seen.keeps(slip: _limits?.slipRoad, map: _osm);

  /// The route has led off the road, but not yet so far that the map shows on which one
  /// the car is now.
  bool get _slipRoadBegins {
    final pos = _pos, limits = _limits;
    if (!_seen.holds || pos == null || limits == null || limits.slipRoad == true) return false;
    return limits.ways.any((w) => w.isSlipRoad && distanceMeters(w.line.first, pos) <= _begins);
  }
}
