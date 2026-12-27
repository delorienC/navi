import 'graph.dart';
import 'roads.dart';

/// Something to say: before edge [at] of the path, about the road of edge [on].
typedef Turn = ({int at, int on, String type, String? modifier, int? exit, double? exitAngle});

/// The manoeuvres along [path], as OSRM names them. Where one only drives on,
/// there is none.
List<Turn> maneuvers(Graph g, List<int> path) {
  final turns = <Turn>[];
  for (var k = 1; k < path.length; k++) {
    final from = path[k - 1], to = path[k];
    if (g.road(to).type.roundabout && !g.road(from).type.roundabout) {
      var m = k, exit = 0;
      while (m < path.length && g.road(path[m]).type.roundabout) {
        // Every road that leads out, up to and with the one taken.
        if (g.out[g.head(path[m])].any((e) => !g.road(e).type.roundabout)) exit++;
        m++;
      }
      final out = m < path.length;
      final angle = out ? (g.bearing(path[m]) - g.bearing(from, atEnd: true) + 540) % 360 - 180 : null;
      turns.add((
        at: k,
        on: out ? m : k,
        type: 'roundabout',
        modifier: angle == null ? null : _side(angle),
        exit: out ? exit : null,
        exitAngle: angle,
      ));
      k = m;
      continue;
    }
    if (g.road(from).type.roundabout) continue;
    final found = _at(g, from, to);
    if (found != null) turns.add((at: k, on: k, type: found.$1, modifier: found.$2, exit: null, exitAngle: null));
  }
  return turns;
}

/// Turn angle (right positive) as OSRM calls it.
String _side(double angle) {
  final a = angle.abs();
  if (a <= 20) return 'straight';
  if (a >= 170) return 'uturn';
  final side = angle > 0 ? 'right' : 'left';
  return a <= 50 ? 'slight $side' : (a <= 130 ? side : 'sharp $side');
}

bool _sameRoad(Road a, Road b) => (a.name.isNotEmpty && a.name == b.name) || (a.ref.isNotEmpty && a.ref == b.ref);

/// To which side one joins: away from the side the ramp comes from. The bend
/// of the ramp itself does not tell.
String _mergeSide(Graph g, int ramp) {
  final own = g.bearing(ramp, atEnd: true);
  for (final e in g.into(g.head(ramp))) {
    if (e == ramp || !g.road(e).type.kind.isHighway) continue;
    final angle = (own - g.bearing(e, atEnd: true) + 540) % 360 - 180;
    return angle > 0 ? 'slight right' : 'slight left';
  }
  return 'slight left';
}

(String, String?)? _at(Graph g, int from, int to) {
  final a = g.road(from).type.kind, b = g.road(to).type.kind;
  final angle = g.turn(from, to);
  // The other roads one could take here (yards and driveways do not count).
  final others = [
    for (final e in g.out[g.head(from)])
      if (e != to && e != (from ^ 1) && g.road(e).type.kind != RoadKind.service) e,
  ];
  if (angle.abs() >= 170) return ('turn', 'uturn');
  // The motorway has no other way out where a ramp joins it.
  if (a.isRamp && b.isHighway && angle.abs() < 50) return ('merge', _mergeSide(g, from));
  if (others.isEmpty) return null;
  final angles = {for (final e in others) e: g.turn(from, e)};
  // Left or right of the other road that goes about the same way.
  String keep(Iterable<double> alternatives) {
    final nearest = alternatives.reduce((x, y) => (x - angle).abs() <= (y - angle).abs() ? x : y);
    return angle >= nearest ? 'slight right' : 'slight left';
  }

  final fast = a.isHighway || a.isRamp;
  final forkWith = [
    for (final e in others)
      if (angles[e]!.abs() < 50 && (g.road(e).type.kind.isHighway || g.road(e).type.kind.isRamp)) e,
  ];
  if (a.isHighway && b.isRamp && forkWith.any((e) => g.road(e).type.kind.isHighway)) {
    return ('off ramp', keep(forkWith.map((e) => angles[e]!)));
  }
  if (b.isRamp && !fast) return ('on ramp', angle.abs() <= 20 ? keep(angles.values) : _side(angle));
  if (fast && angle.abs() < 50 && forkWith.isNotEmpty) {
    // Staying on the motorway while a ramp leaves is nothing to say.
    final stay = b.isHighway && forkWith.every((e) => g.road(e).type.kind.isRamp);
    return stay ? null : ('fork', keep(forkWith.map((e) => angles[e]!)));
  }

  if (_sameRoad(g.road(from), g.road(to))) {
    if (angle.abs() < 45) return null;
    final straighter = others.any((e) => angles[e]!.abs() < angle.abs() - 20);
    final follows = angle.abs() < 100 && !others.any((e) => _sameRoad(g.road(from), g.road(e)));
    return straighter || !follows ? ('continue', _side(angle)) : null;
  }
  if (angle.abs() <= 25) {
    // Only if another road goes almost the same way and is as big.
    final rival = [
      for (final e in others)
        if (angles[e]!.abs() <= 35 && g.road(e).type.kind.index <= b.index + 1) angles[e]!,
    ];
    return rival.isEmpty ? null : ('turn', keep(rival));
  }
  // A bend of the road with side roads far off is no turn.
  if (angle.abs() <= 45 && a == b && others.every((e) => angles[e]!.abs() > 70)) return null;
  return ('turn', _side(angle));
}
