import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';

/// Finds a turn from the way the car drove, without a route. It looks at the
/// path of the last 150 m once the car has driven on straight for 30 m after
/// the turn: the bearing before and the bearing after must differ.
///
/// Careful by design (a wrong end of an own limit costs the driver more than
/// a missing one): U-turns, hairpins, wide bends and a wobbling GPS end
/// nothing. Without road data only a tight, clear turn counts (60 to 120
/// degrees within 30 m of path, at low speed). With road data a turn of 50 to
/// 135 degrees counts when the car is on another road than before.
class TurnDetector {
  static const keepEvery = 8.0;
  static const window = 150.0;
  static const settle = 30.0; // straight driving after the turn
  static const legLength = 30.0;
  static const minTurn = 60.0, maxTurn = 120.0; // without road data
  static const minTurnRoad = 50.0, maxTurnRoad = 135.0; // with road data
  static const tightArc = 30.0; // the turn happens within this much path
  static const roadArc = 60.0;
  static const slowMs = 11.0; // about 40 km/h
  static const steadyGap = 25.0; // each leg itself must be straight
  static const quiet = 150.0; // nothing again right after a turn

  final _pts = <LatLng>[];
  final _cum = <double>[];
  final _ways = <int?>[];
  final _speeds = <double>[];
  double _lastFire = -1e9;
  double _since = -1e9;
  double _driven = 0;

  /// Forgets the path (a new drive).
  void reset() {
    _pts.clear();
    _cum.clear();
    _ways.clear();
    _speeds.clear();
    _lastFire = -1e9;
    _since = -1e9;
    _driven = 0;
  }

  /// An own limit begins now: a turn before this moment does not end it.
  void markStart() => _since = _driven;

  /// One fix. [wayId] is the road the car is on, null if unknown. Returns
  /// true when a turn has just been completed.
  bool update(LatLng pos, double speedMs, {int? wayId}) {
    if (_pts.isNotEmpty) {
      final d = distanceMeters(_pts.last, pos);
      if (d < keepEvery) return false;
      _driven += d;
    }
    _pts.add(pos);
    _cum.add(_driven);
    _ways.add(wayId);
    _speeds.add(speedMs);
    while (_cum.length > 2 && _driven - _cum[1] > window + 20) {
      _pts.removeAt(0);
      _cum.removeAt(0);
      _ways.removeAt(0);
      _speeds.removeAt(0);
    }
    if (_driven - _lastFire < quiet || _driven - _cum.first < window - 12) return false;
    return _check();
  }

  int _at(double back) {
    final target = _driven - back;
    var i = _cum.length - 1;
    while (i > 0 && _cum[i] > target) {
      i--;
    }
    return i;
  }

  double _bearing(int a, int b) => bearingDegrees(_pts[a], _pts[b]);

  bool _check() {
    final end = _pts.length - 1;
    final outStart = _at(settle);
    final inEnd = _at(window - legLength - 10);
    final inStart = _at(window);
    if (inStart >= inEnd || inEnd >= outStart || outStart >= end) return false;
    if (!_straight(inStart, inEnd) || !_straight(outStart, end)) return false;
    final turn = angleBetween(_bearing(inStart, inEnd), _bearing(outStart, end));
    if (turn < minTurnRoad || turn > maxTurnRoad) return false;
    final wayBefore = _ways[inEnd], wayNow = _ways[end];
    final onRoad = wayBefore != null && wayNow != null;
    final found = _arc(inEnd, outStart, turn);
    if (found == null || found.$2 < _since) return false;
    final arc = found.$1;
    final ok = onRoad
        ? wayBefore != wayNow && arc <= roadArc
        : turn >= minTurn && turn <= maxTurn && arc <= tightArc && _slow(inEnd, end);
    if (ok) _lastFire = _driven;
    return ok;
  }

  bool _slow(int a, int b) {
    var sum = 0.0;
    for (var i = a; i <= b; i++) {
      sum += _speeds[i];
    }
    return sum / (b - a + 1) <= slowMs;
  }

  /// No bend inside the leg from [a] to [b].
  bool _straight(int a, int b) {
    final mid = (a + b) ~/ 2;
    if (mid == a || mid == b) return true;
    return angleBetween(_bearing(a, mid), _bearing(mid, b)) <= steadyGap;
  }

  /// The length of path in which 80 % of the turn from [a] to [b] happens, and
  /// where along the drive its middle lies; null if the path wobbles instead
  /// of turning one way.
  (double, double)? _arc(int a, int b, double turn) {
    final steps = <double>[]; // signed change of bearing at each point
    final lens = <double>[];
    for (var i = a; i + 2 <= b; i++) {
      var d = _bearing(i + 1, i + 2) - _bearing(i, i + 1);
      d = (d + 540) % 360 - 180;
      steps.add(d);
      lens.add(_cum[i + 2] - _cum[i + 1]);
    }
    if (steps.isEmpty) return null;
    final total = steps.fold(0.0, (s, v) => s + v);
    final wobble = steps.fold(0.0, (s, v) => s + v.abs());
    if (total.abs() < turn - 30 || wobble > total.abs() + 40) return null;
    var best = double.infinity;
    for (var s = 0; s < steps.length; s++) {
      var part = 0.0, len = 0.0;
      for (var e = s; e < steps.length; e++) {
        part += steps[e];
        len += lens[e];
        if (part.abs() >= total.abs() * 0.8) {
          if (len < best) best = len;
          break;
        }
      }
    }
    if (!best.isFinite) return null;
    var run = 0.0, mid = _cum[a];
    for (var i = 0; i < steps.length; i++) {
      run += steps[i];
      if (run.abs() >= total.abs() / 2) {
        mid = _cum[a + i + 1];
        break;
      }
    }
    return (best + keepEvery, mid);
  }
}
