part of 'speed_watch.dart';

/// Limits without a destination ("free drive") and beside the route: the
/// roads around the car are loaded, and own limits of earlier drives are
/// found again by place and direction.
extension SpeedWatchFree on SpeedWatch {
  /// A remembered stretch begins within this distance of its start (m) ...
  static const memoryNear = 25.0;

  /// ... with the car heading within this angle of the way it was driven, and
  /// lasts while the car stays this close to the driven way (m).
  static const memoryHeadingGap = 60.0;
  static const memoryStay = 40.0;

  /// Free drive: no route, but limits, own signs, town borders and warnings
  /// work. Own limits stay until the navigation or the free drive ends.
  void startFree() {
    _cancel();
    _free = true;
    _detector.reset();
    final limits = _limits = RouteSpeedLimits.free(service: _service);
    _takeOver(limits);
    unawaited(
      _storage.townGates().then((g) {
        if (_gates.isEmpty) _gates = g;
      }),
    );
    if (!own.active) unawaited(_restore());
    unawaited(_loadFreeMemory());
  }

  /// True in free drive.
  bool get free => _free;

  Future<void> _loadFreeMemory() async {
    final trails = await _storage.ownTrails();
    final gates = await _storage.townGates();
    if (!_free) return;
    _freeTrails = [
      for (final t in trails.reversed)
        // Without a route nobody knows whether the car takes the exit again.
        if (t.from != null && !_isTownStretch(t, gates) && !saidForTurn(t, trails)) t,
    ];
  }

  /// The way the trail was driven at its start, in degrees; null if unknown.
  double? _startBearing(OwnTrail t) {
    final from = t.from!;
    for (final p in [...t.path, ?t.to]) {
      if (distanceMeters(from, p) >= 30) return bearingDegrees(from, p);
    }
    return null;
  }

  bool _onTrail(OwnTrail t, LatLng pos) {
    final to = t.to;
    if (to != null && distanceMeters(pos, to) <= memoryNear) return false; // reached its end
    final line = t.path.length >= 2 ? t.path : [t.from!, ?to];
    if (line.length < 2) return distanceMeters(pos, t.from!) <= 2000;
    return projectOnLine(pos, line, cumulativeDistances(line)).offset <= memoryStay;
  }

  /// Free drive: sets the own limit of a remembered stretch when the car
  /// passes its start in its direction and takes it away at its end.
  bool _applyFreeMemory(LatLng pos, double? heading) {
    final m = _freeActive;
    if (m != null) {
      if (!own.active) {
        _freeActive = null;
      } else if (m.length == null && !_onTrail(m, pos)) {
        own.clear();
        _freeActive = null;
        unawaited(_storage.clearOwnLimit());
        _backToTown();
        return true;
      }
      return false;
    }
    if ((own.active && !_townHolds) || heading == null) return false;
    for (final t in _freeTrails) {
      final key = t.encode();
      if (_used.contains(key) || !_atStart(t, pos)) continue;
      final b = _startBearing(t);
      if (b != null && angleBetween(heading, b) > memoryHeadingGap) continue;
      _used.add(key);
      if (_townHolds) _closeTrail(pos);
      _freeActive = t;
      own.restore(t.sign, t.sign == liftSign || t.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(t.kmh), window: t.window);
      // Set up to [memoryNear] before its sign: that way does not count yet.
      final early = distanceMeters(pos, t.from!);
      final ahead = angleBetween(heading, bearingDegrees(pos, t.from!)) < 90;
      _takeLength(t.length, ahead ? -early : early);
      return true;
    }
    return false;
  }

  /// At the beginning of [t]. One for an exit begins on the slip road only,
  /// and there some way in: which road it is shows late.
  bool _atStart(OwnTrail t, LatLng pos) {
    if (!t.exit) return distanceMeters(pos, t.from!) <= memoryNear;
    if (!(_limits?.onSlipRoad ?? false)) return false;
    var driven = 0.0, last = t.from!;
    for (final p in [t.from!, ...t.path]) {
      driven += distanceMeters(last, p);
      last = p;
      if (driven > 200) return false;
      if (distanceMeters(pos, p) <= memoryNear) return true;
    }
    return false;
  }

  Future<void> _loadRemembered(RouteResult route) async {
    final trails = await _storage.ownTrails();
    final gates = await _storage.townGates();
    if (_route != route) return;
    // The town's 50 and its end are the border's business, not a stretch.
    _remembered = [
      for (final s in rememberedStretches(route.points, route.cumulative, trails, steps: route.steps))
        if (!_isTownStretch(s.trail, gates)) s,
    ];
    _carryMemory(route);
  }

  /// A new route while a remembered limit holds: its stretch is found again,
  /// with the metres of this route, so the next turn on it does not end it.
  void _carryMemory(RouteResult route) {
    final m = _fromMemory, key = m?.trail.encode();
    if (m == null || !own.active) return;
    final again =
        _remembered.where((s) => s.trail.encode() == key).firstOrNull ??
        restOfStretch(m.trail, route.points, route.cumulative);
    if (again == null) return;
    _fromMemory = again;
    if (!_remembered.contains(again)) _remembered = [..._remembered, again];
  }

  /// Sets the limit of a remembered stretch when it begins and takes it away
  /// at its end. Returns true if something changed.
  bool _applyMemory(double along) {
    final m = _fromMemory;
    if (m != null && !own.active) _fromMemory = null;
    if (m != null && own.active) {
      if (along <= m.end) return false;
      own.clear();
      _fromMemory = null;
      unawaited(_storage.clearOwnLimit());
      _backToTown();
      return true;
    }
    if (own.active && !_townHolds) return false;
    for (final s in _remembered) {
      final key = s.trail.encode();
      if (_used.contains(key) || !s.contains(along)) continue;
      _used.add(key);
      if (_townHolds) _closeTrail(_pos);
      _fromMemory = s;
      final t = s.trail;
      own.restore(t.sign, t.sign == liftSign || t.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(t.kmh), window: t.window);
      _takeLength(t.length, along - s.start);
      return true;
    }
    return false;
  }

  /// True while a remembered limit holds and the car follows the way driven
  /// then: that way led through the turn.
  bool _followsMemory(LatLng pos) {
    final m = _freeActive;
    return m != null && _trail == null && m.length == null && m.path.length >= 2 && _onTrail(m, pos);
  }

  /// Without a route (free drive, or beside the old route) the own limit ends
  /// at a turn found from the way driven; see [TurnDetector]. Feeds the
  /// detector with every fix; true when a turn was just completed.
  bool _freeTurn(LatLng pos, double speedMs, double? heading) {
    if (own.sign != _turnSign) {
      _turnSign = own.sign;
      _turns.markStart();
    }
    return _turns.update(pos, speedMs, wayId: _limits?.wayIdAt(pos, heading));
  }

  /// How far a place may lie off the line of travel, and the farthest a place
  /// is trusted without a road that leads to it (m).
  static const aheadCone = 25.0;
  static const aheadStraight = 10.0;
  static const aheadWithoutRoad = 200.0;

  /// Is [target], reached in direction [there], reliably ahead of a car at
  /// [pos] driving [heading]? Yes when the car is on the same road as the
  /// place, or when the place lies close and straight ahead. Else it is left
  /// out: a wrong hint is worse than none.
  bool _reliablyAhead(LatLng pos, double heading, LatLng target, double there, double horizon) {
    final d = distanceMeters(pos, target);
    if (d < 15 || d > horizon) return false;
    final gap = angleBetween(heading, bearingDegrees(pos, target));
    if (gap > aheadCone || angleBetween(heading, there) > 45) return false;
    final here = _limits?.wayIdAt(pos, heading), at = _limits?.wayIdAt(target, there);
    if (here != null && here == at) return true;
    return d <= aheadWithoutRoad && gap <= aheadStraight;
  }

  /// Free drive: own limits of earlier drives and town borders that lie ahead
  /// in the direction of travel, with [AheadSpot.along] the distance from the
  /// car. Limits of the map are not given: without a route the road ahead is
  /// not known well enough.
  List<AheadSpot> freeAhead(
    LatLng pos,
    double? heading, {
    double horizon = 525,
    List<RoadSign> signs = const [],
    bool higher = false,
  }) {
    if (!_free || heading == null) return const [];
    final current = shownLimit;
    final out = <AheadSpot>[];
    for (final t in _freeTrails) {
      final from = t.from!;
      final dir = _startBearing(t);
      if (t.exit ||
          dir == null ||
          !(t.window?.contains(_now()) ?? true) ||
          _used.contains(t.encode()) ||
          !_reliablyAhead(pos, heading, from, dir, horizon)) {
        continue;
      }
      final key = 'own:${from.latitude.toStringAsFixed(4)},${from.longitude.toStringAsFixed(4)}';
      final d = distanceMeters(pos, from);
      if (t.kmh < 0) {
        if (current != null) out.add(AheadSpot(key, AheadKind.limitEnds, d, own: true));
      } else if (higher || current == null || t.kmh < current) {
        out.add(AheadSpot(key, AheadKind.limit, d, kmh: t.kmh, own: true, from: current));
      }
    }
    for (final g in _gates) {
      final into = angleBetween(heading, g.inward) <= 45;
      final out_ = angleBetween(heading, (g.inward + 180) % 360) <= 45;
      if (!into && !out_) continue;
      final there = into ? g.inward : (g.inward + 180) % 360;
      if (!_reliablyAhead(pos, heading, g.at, there, horizon)) continue;
      final d = distanceMeters(pos, g.at);
      if (into && !_town && (higher || current == null || 50 < current)) {
        out.add(AheadSpot('gate:${g.key}', AheadKind.limit, d, kmh: 50, own: true, from: current));
      } else if (out_ && _town) {
        out.add(AheadSpot('gate:${g.key}', AheadKind.limitEnds, d, own: true));
      }
    }
    if (openRoad) {
      for (final s in signs) {
        if (s.kind != SignKind.priority) continue;
        if (!_reliablyAhead(pos, heading, s.at, s.bearing ?? heading, horizon)) continue;
        out.add(AheadSpot('junction:${s.id}', AheadKind.junction, distanceMeters(pos, s.at)));
      }
    }
    return out;
  }

  /// True on a country road: not in a town, no limit up to 50, no motorway.
  /// With the road class only guessed, the limit or else the speed must be
  /// above 50 km/h.
  bool get openRoad {
    if (_town) return false;
    final shown = shownLimit;
    if (shown != null && shown <= 50) return false;
    if (_guessedClass) return (shown ?? _speedMs * 3.6) > 50;
    return _roadClass == RoadClass.rural;
  }
}
