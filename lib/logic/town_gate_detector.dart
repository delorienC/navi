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
/// without a heading. Each pass counts once; the border is armed again when
/// the car is [rearm] metres away.
class TownGateDetector {
  static const radius = 30.0;
  static const headingGap = 60.0;
  static const rearm = 150.0;

  final _inside = <String, int>{};
  final _fired = <String>{};

  GateHit? update(LatLng pos, double? heading, List<TownGate> gates) {
    GateHit? hit;
    for (final g in gates) {
      final d = distanceMeters(pos, g.at);
      if (d > rearm) _fired.remove(g.key);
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
        hit = GateHit(g, into);
      }
    }
    return hit;
  }

  /// Forgets what was seen, e.g. at the start of a navigation.
  void reset() {
    _inside.clear();
    _fired.clear();
  }
}
