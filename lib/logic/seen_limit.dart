import '../services/speed_limit.dart';

/// A limit the camera has read holds until the next sign, or until the car comes to
/// another road: a limit of the exit ends with the exit. What the driver has said or
/// tapped does not end there, see OwnLimit.
///
/// A limit before a slip road goes on along it while it is lower than what the map has
/// for the slip road: too low is better than too high.
class SeenLimit {
  /// So many fixes in a row say that the road is another one.
  static const _sure = 3;

  /// A sign this close (m) before the end of a slip road is one of the road behind it.
  static const _atEnd = 50.0;

  int? _kmh;
  bool? _slip; // the road it holds on is a slip road
  bool _entered = false; // from a road to a slip road, whose limit is not known yet
  int _other = 0;
  double _driven = 0;

  bool get holds => _kmh != null;

  void begin(int kmh) {
    clear();
    _kmh = kmh;
  }

  void clear() {
    _kmh = _slip = null;
    _entered = false;
    _other = 0;
    _driven = 0;
  }

  /// A turn, a ramp or a bend does not end it here: it goes on along the slip road.
  /// [map]: the limit the map has where the car is.
  bool keeps({required bool? slip, required SpeedLimit map}) =>
      holds && (slip ?? false) && (_slip == true && !_entered || _lower(map));

  /// One fix after [metres]; [slip]: the car is on a slip road, null where no road is
  /// known. True if the limit ends here.
  bool drive(double metres, {required bool? slip, required SpeedLimit map}) {
    if (!holds) return false;
    _driven += metres;
    if (slip == null) return false;
    _slip ??= slip;
    if (slip != _slip) {
      if (++_other < _sure) return false;
      _slip = slip;
      if (!slip && _driven > _atEnd + metres * _sure) return true;
      _entered = slip;
    }
    _other = 0;
    if (!_entered || !map.showable) return false;
    _entered = false;
    return !_lower(map);
  }

  bool _lower(SpeedLimit map) => !map.showable || map.kmh == null || _kmh! < map.kmh!;
}
