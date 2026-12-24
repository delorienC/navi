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

  /// A border said this recently is meant wherever the car is by now.
  static const saidWithin = Duration(minutes: 3);
  static const saidWithinMetres = 2000.0;

  /// Removes the town border the driver means: the one said just now, else the
  /// nearest here on this road. [end]: only one where a town ends; otherwise a
  /// beginning, and an end if there is none. Without its beginning the town is
  /// over, without its end it goes on. Returns what it was and how to take it
  /// back, null if there is no such border.
  ({bool start, void Function() back})? removeTownHere({required bool end}) {
    final at = _pos;
    if (at == null) return null;
    final said = _said, heading = _heading;
    final near = [
      if (said != null &&
          _now().difference(said.time) <= saidWithin &&
          distanceMeters(at, said.gate.at) <= saidWithinMetres)
        // Found by its place: read back from the device it is another object.
        for (final g in _gates)
          if (g.key == said.gate.key) (gate: g, start: said.inward, passed: true),
      for (final g in [..._gates]..sort((a, b) => distanceMeters(at, a.at).compareTo(distanceMeters(at, b.at))))
        if (distanceMeters(at, g.at) <= lookAhead && _sameRoad(g, heading))
          (gate: g, start: g.entering(heading), passed: _isPassed(g, at, heading)),
    ];
    final hit = near.where((n) => n.start == !end).firstOrNull ?? (end ? null : near.firstOrNull);
    if (hit == null) return null;
    final before = townState;
    // The 50 or the lifting noted together with the border goes with it.
    final trails = [for (final t in _saved) if (_isTownStretch(t, [hit.gate])) t];
    _setGates([for (final g in _gates) if (g != hit.gate) g]);
    if (trails.isNotEmpty) _swapSaved(trails, const []);
    if (hit.passed && hit.start && _town) {
      final held = _townHolds;
      _town = false;
      if (held) {
        dropOpenStretch();
        release();
      }
    } else if (hit.passed && !hit.start && !_town && !_leave.motorway) {
      _town = true;
      _leave.restart();
      if (!own.active || own.sign == liftSign) {
        dropOpenStretch();
        _backToTown();
      }
    }
    _refresh();
    _onChange();
    void back() {
      restoreTown(before);
      if (trails.isNotEmpty) _swapSaved(const [], trails);
    }

    return (start: hit.start, back: back);
  }

  bool _sameRoad(TownGate g, double? heading) {
    if (heading == null) return true;
    final d = angleBetween(heading, g.inward);
    return d <= TownGate.sameAxis || d >= 180 - TownGate.sameAxis;
  }

  bool _isPassed(TownGate g, LatLng at, double? heading) =>
      heading == null || distanceMeters(at, g.at) < 5 || angleBetween(heading, bearingDegrees(at, g.at)) > 90;
}
