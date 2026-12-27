import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import 'turn_detector.dart';

/// "Tempo 60 rechts": a limit that waits for the exit it was said for. It
/// holds once the car is on the slip road, or has turned off to that side; if
/// the car drives on, it is forgotten.
class ExitPlan {
  /// The exit comes within this way after the sign (m).
  static const within = 1500.0;

  /// So many fixes in a row on the slip road, like a limit of the map.
  static const confirmations = 2;

  final _turns = TurnDetector();
  ({int kmh, bool left, void Function(bool slipRoad) onTake})? _plan;
  double _driven = 0;
  double? _course;
  LatLng? _last;
  int _onSlip = 0;

  bool get waiting => _plan != null;

  void set(int kmh, {bool left = false, required void Function(bool slipRoad) onTake}) {
    _plan = (kmh: kmh, left: left, onTake: onTake);
    _driven = 0;
    _onSlip = 0;
    _course = null;
    _turns.markStart();
  }

  void cancel() => _plan = null;

  /// The trip ended.
  void reset() {
    cancel();
    _turns.reset();
    _last = null;
  }

  /// One fix; [slipRoad]: the car is on an exit or ramp.
  void feed(LatLng pos, double speedMs, double? heading, {required bool slipRoad, int? wayId}) {
    final turned = _turns.update(pos, speedMs, wayId: wayId);
    final last = _last;
    _last = pos;
    final plan = _plan;
    if (plan == null) return;
    if (last != null) _driven += distanceMeters(last, pos);
    _course ??= heading;
    _onSlip = slipRoad ? _onSlip + 1 : 0;
    if (_onSlip >= confirmations || (turned && _toSide(heading, plan.left))) {
      _plan = null;
      plan.onTake(slipRoad);
    } else if (_driven > within) {
      _plan = null;
    }
  }

  bool _toSide(double? heading, bool left) {
    final from = _course;
    if (from == null || heading == null) return true;
    final turn = (heading - from + 540) % 360 - 180;
    return left ? turn < 0 : turn > 0;
  }
}
