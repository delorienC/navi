import '../texts_hazard.dart';
import 'game/road_sign.dart';
import 'game/sign_kind.dart';
import 'navi_controller.dart';

/// Says a remembered danger sign ahead once, about ten seconds before it. Only signs on the way of the car and in its direction, and none
/// that was put in on this very trip.
class HazardWatch {
  static const seconds = 10.0;
  static const nearest = 100.0, farthest = 500.0;

  /// Closer than this it is too late to say it.
  static const tooLate = 40.0;

  /// Signs this close to each other are said together, two at most.
  static const samePlace = 60.0;

  /// Bends are only said outside a town from this speed on (m/s).
  static const bendSpeed = 70 / 3.6;

  static const _bends = {
    SignKind.curve,
    SignKind.curveRight,
    SignKind.curveLeft,
    SignKind.doubleCurveRight,
    SignKind.doubleCurveLeft,
  };

  final _said = <int>{};

  void reset() => _said.clear();

  /// What to say on this fix, null for nothing. [busy]: the voice speaks.
  String? feed(NaviController c, {required bool busy}) {
    if (!c.game.on) return null;
    final reach = (c.speed * seconds).clamp(nearest, farthest);
    final near = <({RoadSign sign, double meters})>[];
    final around = <int>{};
    for (final s in c.game.signs) {
      if (!HazardTexts.said.containsKey(s.kind) || c.game.isFresh(s)) continue;
      final m = c.way.ahead(s.at, s.bearing);
      if (m == null) continue;
      around.add(s.id);
      if (m >= tooLate && m <= reach + samePlace) near.add((sign: s, meters: m));
    }
    _said.retainAll(around); // passed: the next time it is said again
    if (busy) return null;
    near.sort((a, b) => a.meters.compareTo(b.meters));
    final bends = c.speed >= bendSpeed && !c.limits.inTown;
    final open = [
      for (final n in near)
        if (!_said.contains(n.sign.id) && (bends || !_bends.contains(n.sign.kind))) n,
    ];
    if (open.isEmpty || open.first.meters > reach) return null;
    final first = open.first;
    final place = [
      for (final n in open)
        if (n.meters - first.meters <= samePlace) n.sign,
    ];
    _said.addAll([for (final s in place) s.id]);
    return HazardTexts.spoken({for (final s in place) s.kind}.toList(), _round(first.meters));
  }

  static int _round(double m) => m < 100 ? (m / 10).round() * 10 : (m / 50).round() * 50;
}
