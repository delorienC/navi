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
    _limits = RouteSpeedLimits.free(service: _service);
    unawaited(_storage.townGates().then((g) {
      if (_gates.isEmpty) _gates = g;
    }));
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
        if (t.from != null && !_isTownStretch(t, gates)) t,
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
      } else if (!_onTrail(m, pos)) {
        own.clear();
        _freeActive = null;
        unawaited(_storage.clearOwnLimit());
        return true;
      }
      return false;
    }
    if (own.active || heading == null) return false;
    for (final t in _freeTrails) {
      final key = t.encode();
      if (_used.contains(key) || distanceMeters(pos, t.from!) > memoryNear) continue;
      final b = _startBearing(t);
      if (b != null && angleBetween(heading, b) > memoryHeadingGap) continue;
      _used.add(key);
      _freeActive = t;
      own.restore(t.sign, t.sign == liftSign || t.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(t.kmh));
      return true;
    }
    return false;
  }

  Future<void> _loadRemembered(RouteResult route) async {
    final trails = await _storage.ownTrails();
    final gates = await _storage.townGates();
    if (_route != route) return;
    // The town's 50 and its end are the border's business, not a stretch.
    final kept = [
      for (final t in trails)
        if (!_isTownStretch(t, gates)) t,
    ];
    _remembered = rememberedStretches(route.points, route.cumulative, kept);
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
      return true;
    }
    if (own.active) return false;
    for (final s in _remembered) {
      final key = s.trail.encode();
      if (_used.contains(key) || !s.contains(along)) continue;
      _used.add(key);
      _fromMemory = s;
      final t = s.trail;
      own.restore(t.sign, t.sign == liftSign || t.kmh < 0 ? SpeedLimit.none : SpeedLimit.kmh(t.kmh));
      return true;
    }
    return false;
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
}
