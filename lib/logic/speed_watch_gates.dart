part of 'speed_watch.dart';

/// A border just marked: [at] is where the driver said it, [gate] where it lies.
typedef SaidGate = ({TownGate gate, LatLng at, bool inward, DateTime time});

/// The town borders the driver marked. On a later pass the town begins and
/// ends there by itself, in either direction, with or without a network.
extension SpeedWatchGates on SpeedWatch {
  /// A limit set this recently when the border is passed stays on top.
  static const keepOwnFor = Duration(seconds: 10);

  /// An own mark of 50 or a lifting this close to a border is not drawn (m).
  static const markHides = 40.0;

  /// A stretch of 50 or a lifting that begins at a saved town border.
  bool _isTownStretch(OwnTrail t, List<TownGate> gates) {
    final from = t.from;
    if (from == null || !(t.kmh == SpeedWatchTown.townKmh || t.kmh < 0)) return false;
    return gates.any((g) => distanceMeters(g.at, from) <= SpeedWatchGates.markHides);
  }

  /// The saved town borders, oldest first.
  List<TownGate> get townGates => _gates;

  /// Changes with every automatic start or end of the town.
  int get autoTownId => _autoTownId;

  /// The last automatic change was the start of a town.
  bool get autoTownStarted => _autoTownStarted;

  /// The town began by itself and its 50 is still the limit in force.
  bool get autoTownStartedNow => _autoTownId > 0 && _autoTownStarted && _town && own.sign == SpeedWatchTown.townKmh;

  /// The lifting sign on show stems from a town that ended by itself.
  bool get autoTownEndedNow => _autoTownId > 0 && !_autoTownStarted && _autoLiftId == _lift.id;

  /// The border of the town is here: remembers it for the way back. [inward]
  /// is true for "Ortschaft" (the car drives into the town), false for
  /// "Ortschaft Ende" (the car drives out of it).
  void _markGate({required bool inward}) {
    final at = _pos;
    final bearing = _heading ?? _routeBearing();
    if (at == null || bearing == null) return;
    final gate = TownGate(at, inward ? bearing : (bearing + 180) % 360);
    // "Ortschaft" ... "Ortschaft minus 200": the same border, now at its place.
    final said = _said;
    final again = _corrects && said != null && said.inward == inward && _saidJustNow(said) && _gates.contains(said.gate)
        ? said.gate
        : null;
    _setGates(
      withGate([
        for (final g in _gates)
          if (g != again) g,
      ], gate),
    );
    _said = (gate: gate, at: at, inward: inward, time: _now());
    again == null ? onGate?.call(gate, inward) : onGateMoved?.call(again.at, gate.at);
  }

  bool _saidJustNow(SaidGate said) => _now().difference(said.time) <= SpeedWatchBack.fresh;

  /// "minus 20 Meter" for a border without a stretch of its own.
  bool _moveGate(SaidGate said, double meters) {
    final place = _track.before(said.at, meters);
    if (place == null || !_gates.contains(said.gate)) return false;
    final gate = TownGate(place.at, said.gate.inward);
    _setGates(
      withGate([
        for (final g in _gates)
          if (g != said.gate) g,
      ], gate),
    );
    onGateMoved?.call(said.gate.at, gate.at);
    _said = (gate: gate, at: said.at, inward: said.inward, time: said.time);
    _onChange();
    return true;
  }

  void _setGates(List<TownGate> gates) {
    final old = _gates;
    _gates = gates;
    _gateEdits++;
    unawaited(
      _storage.changeTownGates(
        removed: [
          for (final g in old)
            if (!gates.contains(g)) g,
        ],
        added: [
          for (final g in gates)
            if (!old.contains(g)) g,
        ],
      ),
    );
  }

  /// The saved borders. Reads again if one was marked meanwhile, so it is not
  /// lost from the list.
  Future<List<TownGate>> _readGates() async {
    while (true) {
      final edits = _gateEdits, gates = await _storage.townGates();
      if (edits == _gateEdits) return gates;
    }
  }

  double? _routeBearing() {
    final route = _route;
    if (route == null || route.points.length < 2) return null;
    final a = pointAlong(route.points, route.cumulative, _lastAlong);
    final b = pointAlong(route.points, route.cumulative, _lastAlong + 15);
    return distanceMeters(a, b) < 1 ? null : bearingDegrees(a, b);
  }

  /// Looks at one fix: has the car passed a saved border?
  bool _passGates(LatLng pos, double? heading) {
    if (_gates.isEmpty) return false;
    final hit = _detector.update(pos, heading, _gates);
    if (hit == null) return false;
    return hit.entering ? _townBegins() : _townEnds();
  }

  /// The car drives into a town. Silent. A limit the driver set just now
  /// stays on top; otherwise the 50 applies.
  bool _townBegins() {
    if (_town || _leave.motorway) return false; // a border beside the motorway
    _leave.restart();
    final t = _trail;
    final fresh =
        own.active && own.sign != liftSign && t != null && _now().difference(t.startedAt) <= SpeedWatchGates.keepOwnFor;
    if (fresh) {
      _town = true;
    } else {
      if (own.active) _closeTrail(_pos);
      _fromMemory = null;
      _setTown();
      _trail = null; // no stretch and no mark of its own: the border sign shows it
      _town = true;
    }
    _autoTownId++;
    _autoTownStarted = true;
    return true;
  }

  /// The car drives out of the town. Silent: the 50 ends like "Ende".
  bool _townEnds() {
    if (!_town) return false;
    _town = false;
    if (own.sign == SpeedWatchTown.townKmh) _endBy(_pos);
    _autoLiftId = _lift.id;
    _autoTownId++;
    _autoTownStarted = false;
    return true;
  }
}
