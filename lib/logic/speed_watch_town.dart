part of 'speed_watch.dart';

/// "Ortschaft": the town limit of 50 as a state. Turning does not lift it; a
/// limit set inside the town ends at a turn or at "Tempolimit Ende" and the 50
/// comes back. It ends with "Ortschaft Ende", on the motorway, when the map
/// disagrees and the sign is not kept, and when the navigation ends.
extension SpeedWatchTown on SpeedWatch {
  /// The speed limit in a town.
  static const townKmh = 50;

  /// "Ortschaft": 50 applies at once.
  void startTown() {
    _town = true;
    if (!own.active || own.sign != townKmh || own.blinking) tapSign(townKmh);
    _onChange();
  }

  /// "Ortschaft Ende": 50 does not apply any more, no number is shown.
  void endTown() {
    _town = false;
    if (!own.active || own.sign != liftSign || own.blinking) tapSign(liftSign);
    _onChange();
  }

  /// The state as it is now, for "zurück".
  ({bool town, int? sign}) get townState => (town: _town, sign: own.active ? own.sign : null);

  /// Puts the state back: the limit as it was, the town as it was.
  void restoreTown(({bool town, int? sign}) before) {
    _town = false;
    if (own.sign != before.sign) {
      before.sign == null ? release() : tapSign(before.sign!);
    }
    _town = before.town;
  }

  void _setTown() {
    own.restore(townKmh, const SpeedLimit.kmh(townKmh));
    _blinkPos = null;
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
  bool _turnEnds(LatLng? at) {
    if (_town && own.sign == townKmh) return false;
    _endBy(at);
    if (_town) _setTown();
    return true;
  }

  /// The motorway ends the town.
  void _townMotorway() {
    if (!_town || _guessedClass || _roadClass != RoadClass.motorway) return;
    _town = false;
    if (own.sign == townKmh) _endBy(_pos);
  }
}
