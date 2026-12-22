import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/town_gate.dart';

/// A saved town border the car has just passed.
class GateHit {
  final TownGate gate;

  /// True: the car goes into the town (the town begins), false: out of it.
  final bool entering;

  const GateHit(this.gate, this.entering);
}

/// Watches the position fixes for the saved town borders. A border counts
/// when two fixes in a row lie close to it and the heading runs along its
/// direction (either way); a side street does not count, nor does a fix
/// without a heading. At speed the fixes lie too far apart for that: then the
/// way between two fixes over the border counts, once the next fix confirms
/// it (a single GPS jump does not). Each pass counts once; the border is armed again when
/// the car is [rearm] metres away.
class TownGateDetector {
  static const radius = 30.0;
  static const headingGap = 60.0;
  static const rearm = 150.0;

  /// Fixes further apart than this are a gap, not a way driven.
  static const maxStep = 120.0;

  final _inside = <String, int>{};
  final _fired = <String>{};
  final _crossed = <String, bool>{}; // border passed, into the town or out
  LatLng? _last;

  GateHit? update(LatLng pos, double? heading, List<TownGate> gates) {
    GateHit? hit;
    final last = _last;
    _last = pos;
    for (final g in gates) {
      final d = distanceMeters(pos, g.at);
      if (d > rearm) _fired.remove(g.key);
      final into0 = _crossed.remove(g.key);
      if (into0 != null && hit == null && !_fired.contains(g.key) && _beyond(pos, heading, g, into0)) {
        _fired.add(g.key);
        _inside.remove(g.key);
        hit = GateHit(g, into0);
        continue;
      }
      if (last != null && !_fired.contains(g.key)) {
        final way = _crossing(last, pos, heading, g);
        if (way != null) _crossed[g.key] = way;
      }
      if (d > radius || _fired.contains(g.key) || heading == null) {
        if (d > radius) _inside.remove(g.key);
        continue;
      }
      final into = angleBetween(heading, g.inward) <= headingGap;
      final out = angleBetween(heading, (g.inward + 180) % 360) <= headingGap;
      if (!into && !out) {
        _inside.remove(g.key);
        continue;
      }
      final n = (_inside[g.key] ?? 0) + 1;
      _inside[g.key] = n;
      if (n >= 2 && hit == null) {
        _fired.add(g.key);
        _inside.remove(g.key);
        _crossed.remove(g.key);
        hit = GateHit(g, into);
      }
    }
    return hit;
  }

  static double _course(TownGate g, bool into) => into ? g.inward : (g.inward + 180) % 360;

  /// Metres [p] lies past the border in the driving direction, and beside it.
  static ({double along, double side}) _place(LatLng p, TownGate g, bool into) {
    final d = distanceMeters(g.at, p);
    if (d == 0) return (along: 0, side: 0);
    final a = (bearingDegrees(g.at, p) - _course(g, into)) * math.pi / 180;
    return (along: d * math.cos(a), side: d * math.sin(a));
  }

  bool _beyond(LatLng pos, double? heading, TownGate g, bool into) =>
      heading != null &&
      angleBetween(heading, _course(g, into)) <= headingGap &&
      _place(pos, g, into).along > 0;

  /// Did the way from [a] to [b] lead over the border: true into the town,
  /// false out of it, null not at all.
  bool? _crossing(LatLng a, LatLng b, double? heading, TownGate g) {
    if (heading == null) return null;
    final step = distanceMeters(a, b);
    if (step == 0 || step > maxStep) return null;
    for (final into in const [true, false]) {
      final course = _course(g, into);
      if (angleBetween(heading, course) > headingGap) continue;
      if (angleBetween(bearingDegrees(a, b), course) > headingGap) continue;
      final p = _place(a, g, into), q = _place(b, g, into);
      if (p.along >= 0 || q.along < 0) continue;
      final side = p.side + (q.side - p.side) * -p.along / (q.along - p.along);
      if (side.abs() <= radius) return into;
    }
    return null;
  }

  /// Forgets what was seen, e.g. at the start of a navigation.
  void reset() {
    _inside.clear();
    _fired.clear();
    _crossed.clear();
    _last = null;
  }
}
