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
    _actAt(place, () {
      final sign = own.sign;
      final reopen = _cutBack(place.driven);
      action();
      // The same sign was in force already: only its beginning moves.
      if (reopen && own.active && own.sign == sign && _trail == null) _openTrail();
    });
    _onChange();
  }

  /// "minus 20 Meter" after the sign: its beginning moves back by [meters].
  /// False if no limit was set just now.
  bool moveBack(double meters) {
    final t = _trail, from = t?.from;
    if (t == null || from == null || !own.active || _now().difference(t.startedAt) > fresh) return false;
    final place = _track.before(from, meters);
    if (place == null) return false;
    _actAt(place, () {
      final gate = _gates.lastOrNull;
      if (_cutBack(place.driven)) _openTrail();
      if (gate != null && distanceMeters(gate.at, from) <= 5) {
        _setGates(withGate(_gates, TownGate(place.at, gate.inward)));
      }
    });
    _onChange();
    return true;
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
    final last = _saved.lastOrNull;
    if (last != null && _now().difference(last.endedAt) <= fresh) {
      final path = [...last.path];
      _trim(path, driven);
      final cut = OwnTrail(
          sign: last.sign,
          kmh: last.kmh,
          roadClass: last.roadClass,
          from: last.from,
          to: at,
          startedAt: last.startedAt,
          endedAt: last.endedAt,
          path: path);
      _saved = [..._saved.take(_saved.length - 1), cut];
      unawaited(_storage
          .removeOwnTrail(last)
          .then((_) => _afterStorage(_storage.addOwnTrail(cut))));
    }
    return t != null;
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
