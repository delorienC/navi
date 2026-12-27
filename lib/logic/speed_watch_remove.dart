part of 'speed_watch.dart';

/// "Tempolimit löschen": what the driver remembered on an EARLIER pass and
/// drives by now goes. What was said just now stays; "zurück" takes that back.
extension SpeedWatchRemove on SpeedWatch {
  /// A sign that stands this far ahead is meant, too (m).
  static const lookAhead = 200.0;

  /// Passed signs count for the way of this many seconds, within these bounds
  /// (m): seeing the mistake and saying it takes a while.
  static const lookBackSeconds = 20.0, lookBackLeast = 200.0, lookBackMost = 500.0;

  /// A place this near (m) to the way driven was passed.
  static const besideWay = 30.0;

  /// Said this recently is fresh: not meant by "löschen".
  static const freshFor = Duration(minutes: 3);

  double get _lookBack => (_speedMs * lookBackSeconds).clamp(lookBackLeast, lookBackMost);

  bool _isFresh(DateTime at) => _now().difference(at) <= freshFor;

  /// How many metres ago the car drove past [p] and in which direction; null
  /// if it did not, or too long ago.
  ({double metres, double? bearing})? passed(LatLng p) {
    final metres = _track.drivenSince(p), place = _track.back(metres);
    if (place == null || metres > _lookBack || distanceMeters(place.at, p) > besideWay) return null;
    final heading = _heading, here = _pos;
    // At the front of the way: it may still lie ahead.
    if (metres < 1 &&
        here != null &&
        heading != null &&
        distanceMeters(here, p) >= 5 &&
        angleBetween(heading, bearingDegrees(here, p)) <= 90) {
      return null;
    }
    return (metres: metres, bearing: _track.bearingAt(p) ?? heading);
  }

  /// Removes the driver's old limit the car drives in; else the one it passed
  /// last, else one just ahead. Only of [kmh] if given (-1: the lifting).
  /// Returns its value and how to take it back, null if there is none. The 50
  /// of a town belongs to its border and stays.
  ({int kmh, void Function() back})? removeHere(int? kmh) {
    final at = _pos;
    if (at == null) return null;
    bool meant(int value) => kmh == null ? value > 0 : (value < 0 ? -1 : value) == kmh;
    final sign = own.sign, window = own.window, length = lengthState, open = _trail;
    final set =
        own.active &&
        !_townHolds &&
        sign != null &&
        meant(sign == liftSign ? -1 : sign) &&
        (open == null || !_isFresh(open.startedAt));
    final old = [
      for (final t in _saved)
        if (meant(t.kmh) && !_isFresh(t.startedAt) && !_isTownStretch(t, _gates)) t,
    ];
    var gone = [
      for (final t in old)
        if (_isHere(t, at)) t,
    ];
    if (!set && gone.isEmpty) gone = [?_passedLast(old)];
    if (!set && gone.isEmpty) {
      gone = [
        for (final t in old)
          if (_isAhead(t, at)) t,
      ];
    }
    if (!set && gone.isEmpty) return null;
    if (gone.isNotEmpty) _swapSaved(gone, const []);
    if (set) {
      dropOpenStretch(); // not kept as a stretch
      release();
    }
    void back() {
      if (set) {
        tapSign(sign, window: window);
        restoreLength(length);
      }
      if (gone.isNotEmpty) _swapSaved(const [], gone);
    }

    return (kmh: set ? (sign == liftSign ? -1 : sign) : gone.first.kmh, back: back);
  }

  bool _usable(OwnTrail t, List<LatLng> line) => line.length >= 2 && (!t.exit || (_limits?.onSlipRoad ?? false));

  bool _sameWay(List<LatLng> line, int segment, double? heading) {
    final i = segment.clamp(0, line.length - 2);
    return heading == null || angleBetween(heading, bearingDegrees(line[i], line[i + 1])) <= TrailCover.sameWayGap;
  }

  bool _isHere(OwnTrail t, LatLng at) {
    final line = TrailCover.line(t);
    if (!_usable(t, line)) return false;
    final cum = cumulativeDistances(line), p = projectOnLine(at, line, cum);
    if (p.along >= cum.last - 1 && distanceMeters(at, line.last) > 5) return false; // behind the car
    return p.offset <= TrailCover.near && _sameWay(line, p.segment, _heading);
  }

  OwnTrail? _passedLast(List<OwnTrail> old) {
    OwnTrail? last;
    var least = double.infinity;
    for (final t in old) {
      final line = TrailCover.line(t);
      if (line.length < 2) continue;
      for (var i = 0; i < line.length; i++) {
        final p = passed(line[i]);
        if (p == null || p.metres >= least || !_sameWay(line, i, p.bearing)) continue;
        (last, least) = (t, p.metres);
      }
    }
    return last;
  }

  bool _isAhead(OwnTrail t, LatLng at) {
    final line = TrailCover.line(t), heading = _heading;
    return heading != null &&
        _usable(t, line) &&
        distanceMeters(at, line.first) <= lookAhead &&
        angleBetween(heading, bearingDegrees(at, line.first)) <= SpeedWatchFree.aheadCone &&
        _sameWay(line, 0, heading);
  }

  /// Removes the old town border the driver means: the one passed last, else
  /// the nearest ahead on this road. [end]: only one where a town ends;
  /// otherwise a beginning, and an end if there is none. Without its beginning
  /// the town is over, without its end it goes on, unless the driver marked
  /// another border since. Returns what it was and how to take it back, null
  /// if there is no such border.
  ({bool start, void Function() back})? removeTownHere({required bool end}) {
    final at = _pos;
    if (at == null) return null;
    final said = _said, heading = _heading;
    final fresh = said != null && _isFresh(said.time) ? said.gate.key : null;
    final near = <({TownGate gate, bool start, double? passed, double far})>[];
    for (final g in _gates) {
      if (g.key == fresh) continue; // by its place: read back it is another object
      final p = passed(g.at), way = p == null ? heading : p.bearing, far = distanceMeters(at, g.at);
      if ((p == null && far > lookAhead) || !_sameRoad(g, way)) continue;
      near.add((gate: g, start: g.entering(way), passed: p?.metres, far: far));
    }
    // Passed ones first, the last one before the others; then what lies ahead.
    near.sort((a, b) => (a.passed ?? 10000 + a.far).compareTo(b.passed ?? 10000 + b.far));
    final hit = near.where((n) => n.start == !end).firstOrNull ?? (end ? null : near.firstOrNull);
    if (hit == null) return null;
    final before = townState;
    // The 50 or the lifting noted together with the border goes with it.
    final trails = [
      for (final t in _saved)
        if (_isTownStretch(t, [hit.gate])) t,
    ];
    _setGates([
      for (final g in _gates)
        if (g != hit.gate) g,
    ]);
    if (trails.isNotEmpty) _swapSaved(trails, const []);
    final decides = fresh == null && hit.passed != null && hit == near.first;
    if (decides && hit.start && _town) {
      final held = _townHolds;
      _town = false;
      if (held) {
        dropOpenStretch();
        release();
      }
    } else if (decides && !hit.start && !_town && !_leave.motorway) {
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
}
