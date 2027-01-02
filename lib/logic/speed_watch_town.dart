part of 'speed_watch.dart';

/// "Ortschaft": the town limit of 50 as a state. Turning does not lift it; a
/// limit set inside the town ends at a turn or at "Tempolimit Ende" and the 50
/// comes back. It ends with "Ortschaft Ende", on a motorway, on any road driven
/// like one outside a town ([TownLeave]) and when the navigation ends.
extension SpeedWatchTown on SpeedWatch {
  /// The speed limit in a town.
  static const townKmh = 50;

  /// "Ortschaft": 50 applies at once.
  void startTown() {
    _town = true;
    _leave.restart();
    if (!own.active || own.sign != townKmh) tapSign(townKmh);
    if (!_leave.motorway) _markGate(inward: true);
    _onChange();
  }

  /// "Ortschaft Ende": 50 does not apply any more, no number is shown.
  void endTown() {
    _town = false;
    if (!own.active || own.sign != liftSign) tapSign(liftSign);
    if (!_leave.motorway) _markGate(inward: false);
    _onChange();
  }

  /// The state as it is now, for "zurück".
  ({bool town, int? sign, List<TownGate> gates}) get townState =>
      (town: _town, sign: own.active ? own.sign : null, gates: _gates);

  /// Puts the state back: the limit as it was, the town as it was.
  void restoreTown(({bool town, int? sign, List<TownGate> gates}) before) {
    _town = false;
    _setGates(before.gates);
    if (own.sign != before.sign) {
      before.sign == null ? release() : tapSign(before.sign!);
    }
    _town = before.town;
  }

  /// The 50 in force is the town's and not a limit set on top of it.
  bool get _townHolds => _town && own.sign == townKmh;

  /// Every fix: ends the town without a sign once the car is clearly out of
  /// it. Silent. A limit the driver set stays. No border is remembered here.
  bool _leaveTown(double driven, RoadClass? road) {
    final out = _leave.update(
      driven: driven,
      kmh: _speedMs * 3.6,
      now: _now(),
      road: road,
      limit: _osm.showable ? _osm.kmh : null,
    );
    if (!out || !_town) return false;
    final held = own.sign == townKmh;
    _town = false;
    if (held) _endBy(_pos);
    return true;
  }

  /// A remembered limit inside the town is over: the 50 comes back, without a
  /// stretch or a mark of its own.
  void _backToTown() {
    if (!_town) return;
    _setTown();
    _trail = null;
  }

  void _setTown() {
    own.restore(townKmh, const SpeedLimit.kmh(townKmh));
    _length = null;
    _fromMemory = null; // an old saved stretch must not disturb the state
    _since = _lastAlong;
    _openTrail();
    unawaited(_save());
  }

  /// A tap on the lifting sign inside the town ends a limit set there and the
  /// 50 comes back; with the 50 itself in force it ends the town. True if done.
  bool _townTap(int sign) {
    if (!_town || sign != liftSign) return false;
    if (!own.active || own.sign == townKmh) {
      _town = false;
      return false;
    }
    own.clear();
    _ended(_pos);
    _onOwnCleared?.call();
    _setTown();
    _refresh();
    _onChange();
    return true;
  }

  /// After a tap that switched the own limit off: in the town the 50 returns,
  /// unless the 50 itself was switched off.
  void _townAfterTap(int? before) {
    if (!_town || own.active) return;
    if (before == townKmh) {
      _town = false;
    } else {
      _setTown();
    }
  }

  /// The car turned or left the route: a limit ends, but not the town's 50.
  /// Only joining a motorway (ramp, merge) ends the town; the road class of
  /// the map does not. [step] is the manoeuvre passed, null when the car left
  /// the route.
  bool _turnEnds(LatLng? at, {Maneuver? step, bool notice = true}) {
    if (_town && own.sign == townKmh) {
      if (step == null || !_leavesTown(step)) return false;
      _town = false;
      _endBy(at, turned: true);
      return true;
    }
    if (notice && _seenStays) return false;
    _endBy(at, notice: notice, turned: true);
    if (_town) _setTown();
    return true;
  }

  bool _leavesTown(Maneuver m) => m.type == 'on ramp' || m.type == 'merge';
}
