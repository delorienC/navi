part of 'speed_watch.dart';

/// "Tempolimit löschen": the driver's limits remembered at the car go.
extension SpeedWatchRemove on SpeedWatch {
  /// A stretch that begins this far ahead is meant, too (m).
  static const lookAhead = 200.0;

  /// Removes the own limit in force and the saved stretches here in this
  /// direction, only those of [kmh] if given. Returns how to take it back,
  /// null if there is none. The 50 of a town belongs to its border and stays.
  void Function()? removeHere(int? kmh) {
    final at = _pos;
    if (at == null) return null;
    bool meant(int value) => value > 0 && (kmh == null || value == kmh);
    final sign = own.sign, window = own.window, length = lengthState;
    final set = own.active && !_townHolds && sign != null && meant(sign);
    final gone = [
      for (final t in _saved)
        if (meant(t.kmh) && !_isTownStretch(t, _gates) && _isHere(t, at)) t,
    ];
    if (!set && gone.isEmpty) return null;
    if (gone.isNotEmpty) _swapSaved(gone, const []);
    if (set) {
      dropOpenStretch(); // not kept as a stretch
      release();
    }
    return () {
      if (set) {
        tapSign(sign, window: window);
        restoreLength(length);
      }
      if (gone.isNotEmpty) _swapSaved(const [], gone);
    };
  }

  bool _isHere(OwnTrail t, LatLng at) {
    final line = TrailCover.line(t), heading = _heading;
    if (line.length < 2 || (t.exit && !(_limits?.onSlipRoad ?? false))) return false;
    bool sameWay(int segment) =>
        heading == null ||
        angleBetween(heading, bearingDegrees(line[segment], line[segment + 1])) <= TrailCover.sameWayGap;
    final p = projectOnLine(at, line, cumulativeDistances(line));
    if (p.offset <= TrailCover.near) return sameWay(p.segment.clamp(0, line.length - 2));
    return heading != null &&
        distanceMeters(at, line.first) <= lookAhead &&
        angleBetween(heading, bearingDegrees(at, line.first)) <= SpeedWatchFree.aheadCone &&
        sameWay(0);
  }
}
