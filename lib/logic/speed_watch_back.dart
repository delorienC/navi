part of 'speed_watch.dart';

/// "Tempo 80 minus 20 Meter": the driver spoke after passing the sign, so the
/// limit (or the town border) is put back to where the sign stood.
extension SpeedWatchBack on SpeedWatch {
  /// A stretch begun this short a time ago may still be moved or dropped.
  static const fresh = Duration(minutes: 2);

  /// The place [meters] before where the car was at [spokenAt] (null: now);
  /// null if the way is not known.
  LatLng? placeBack(double meters, {DateTime? spokenAt}) => _track.back(meters, time: spokenAt)?.at;

  /// The direction driven at [at], behind the car.
  double? bearingBack(LatLng at) => _track.bearingAt(at);

  /// Where the own limit in force began, null if unknown.
  LatLng? get ownStart => own.active ? _trail?.from : null;

  /// The place [meters] before [from], which the car has passed.
  LatLng? placeBefore(LatLng from, double meters) => _track.before(from, meters)?.at;

  /// Does [action] (setting a sign) as if the car stood [meters] before the
  /// place where it was at [spokenAt].
  void placedBack(double meters, void Function() action, {DateTime? spokenAt}) {
    final place = _track.back(meters, time: spokenAt);
    if (place == null) return action();
    final gate = _said?.gate;
    _corrects = true;
    _actAt(place, () {
      final sign = own.sign;
      final reopen = _cutBack(place.driven);
      action();
      // The same sign was in force already: only its beginning moves.
      if (reopen && own.active && own.sign == sign && _trail == null) _openTrail();
    });
    _corrects = false;
    final spoken = _track.back(0, time: spokenAt)?.at, said = _said;
    _keepSpoken(spoken);
    if (said != null && spoken != null && !identical(said.gate, gate)) {
      _said = (gate: said.gate, at: spoken, inward: said.inward, time: said.time);
    }
    _onChange();
  }

  /// "minus 20 Meter" after the sign: it begins [meters] before the place
  /// where the driver said it. Said again, the last number holds. False if no
  /// limit was set just now.
  bool moveBack(double meters) {
    final t = _trail, from = t?.from;
    final said = _said;
    // The border came last and began no stretch: 50 was in force already.
    if (said != null &&
        _saidJustNow(said) &&
        (t == null || from == null || (said.time.isAfter(t.startedAt) && distanceMeters(from, said.gate.at) > 5))) {
      return _moveGate(said, meters);
    }
    if (t == null || from == null || !own.active || _now().difference(t.startedAt) > fresh) return false;
    final spoken = _spoken, base = spoken != null && identical(spoken.trail, t) ? spoken.at : from;
    final place = _track.before(base, meters);
    if (place == null) return false;
    _actAt(place, () {
      final gate = _gates.lastOrNull;
      _trail = null;
      _endLastAt(place.driven, touching: from);
      _openTrail();
      if (gate != null && distanceMeters(gate.at, from) <= 5) {
        _setGates(withGate(_gates, TownGate(place.at, gate.inward)));
        onGateMoved?.call(gate.at, place.at);
      }
    });
    _keepSpoken(base);
    _onChange();
    return true;
  }

  void _keepSpoken(LatLng? at) {
    final t = _trail;
    _spoken = t == null || at == null ? null : (trail: t, at: at);
  }

  void _actAt(({LatLng at, double driven}) place, void Function() action) {
    final here = _pos, along = _lastAlong;
    _pos = place.at;
    _lastAlong = math.max(0, along - place.driven);
    action();
    _pos = here;
    _lastAlong = along;
  }

  /// Takes the last [driven] metres from the stretch before: a stretch begun
  /// within them is dropped (true), the one before it ends earlier.
  bool _cutBack(double driven) {
    final t = _trail, at = _pos;
    if (at == null) return false;
    if (t != null && !_beganWithin(t, driven)) {
      _trim(t.path, driven);
      return false;
    }
    _trail = null;
    _endLastAt(driven);
    return t != null;
  }

  /// The stretch before ends at the place [driven] metres back. If it ended
  /// [touching] the limit that moves, it also grows when that moves forward.
  void _endLastAt(double driven, {LatLng? touching}) {
    final last = _saved.lastOrNull, at = _pos;
    if (last == null || at == null || _now().difference(last.endedAt) > fresh) return;
    final end = last.to, path = [...last.path];
    if (end != null && _track.drivenSince(end) > driven) {
      if (touching == null || distanceMeters(end, touching) > 5) return;
      for (final p in _track.since(end)) {
        if (_track.drivenSince(p) >= driven) addPathPoint(path, p);
      }
    }
    _trim(path, driven);
    final cut = OwnTrail(
      sign: last.sign,
      kmh: last.kmh,
      roadClass: last.roadClass,
      from: last.from,
      to: at,
      startedAt: last.startedAt,
      endedAt: last.endedAt,
      path: path,
      window: last.window,
      length: last.length,
      exit: last.exit,
      turned: false, // the limit that moved ends it
    );
    _saved = [..._saved.take(_saved.length - 1), cut];
    unawaited(_storage.removeOwnTrail(last).then((_) => _afterStorage(_storage.addOwnTrail(cut))));
  }

  bool _beganWithin(OpenTrail t, double driven) {
    final from = t.from;
    if (from == null || _now().difference(t.startedAt) > fresh) return false;
    return _track.drivenSince(from) <= driven;
  }

  void _trim(List<LatLng> path, double driven) {
    while (path.isNotEmpty && _track.drivenSince(path.last) < driven) {
      path.removeLast();
    }
  }
}
