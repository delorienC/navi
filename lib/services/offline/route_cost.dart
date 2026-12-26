import 'dart:math' as math;
import 'dart:typed_data';

import '../../route_wish.dart';
import '../route_lights.dart';
import 'graph.dart';
import 'roads.dart';
import 'turns.dart';

/// What driving costs for a wish. The unit differs from wish to wish (seconds,
/// metres, millilitres): costs of two wishes are never compared.
abstract class RouteCost {
  final Graph g;
  const RouteCost(this.g);

  factory RouteCost.of(RouteWish wish, Graph g) => switch (wish) {
        RouteWish.fastest => FastestCost(g),
        RouteWish.shortest => _ShortestCost(g),
        RouteWish.easy => _EasyCost(g),
        RouteWish.economical => _EconomicalCost(g),
        RouteWish.scenic || RouteWish.outing => throw ArgumentError('ScenicRoute finds that one'),
      };

  /// The least a metre can cost, so the estimate of the rest is never too high.
  double get floor;
  double edge(int e);

  /// The turn from [from] into [to], which takes [seconds].
  double turn(int from, int to, double seconds);
}

class FastestCost extends RouteCost {
  const FastestCost(super.g);
  @override
  double get floor => 3.6 / 130;
  @override
  double edge(int e) => g.time(e);
  @override
  double turn(int from, int to, double seconds) => seconds;
}

class _ShortestCost extends RouteCost {
  const _ShortestCost(super.g);
  @override
  double get floor => 1;

  /// Yards and roads for residents only are no short cuts.
  @override
  double edge(int e) {
    final type = g.road(e).type;
    final open = type.through && type.kind != RoadKind.service && type.kind != RoadKind.livingStreet;
    return g.length(e) * (open ? 1 : 3);
  }

  @override
  double turn(int from, int to, double seconds) =>
      seconds >= turningRound ? seconds * 11 : (seconds >= 30 ? 300 : 0);
}

/// Seconds, weighted: what asks for steering, stopping or care counts more.
class _EasyCost extends RouteCost {
  const _EasyCost(super.g);
  static const _light = 12.0, _bend = 0.06, _turn = 25.0, _roundabout = 10.0;
  @override
  double get floor => 3.6 / 130;

  static double _weight(RoadKind kind) => switch (kind) {
        RoadKind.motorway || RoadKind.motorwayLink || RoadKind.trunk || RoadKind.trunkLink => 1,
        RoadKind.primary || RoadKind.primaryLink => 1.1,
        RoadKind.secondary || RoadKind.secondaryLink => 1.2,
        RoadKind.tertiary || RoadKind.tertiaryLink => 1.4,
        RoadKind.livingStreet || RoadKind.service => 3,
        _ => 2,
      };

  @override
  double edge(int e) => g.time(e) * _weight(g.road(e).type.kind) + g.bend(e) * _bend + g.lightsOn(e) * _light;

  @override
  double turn(int from, int to, double seconds) {
    final into = g.road(to).type.roundabout && !g.road(from).type.roundabout;
    return seconds + (seconds >= 6 && !g.road(from).type.roundabout ? _turn : 0) + (into ? _roundabout : 0);
  }
}

/// Millilitres of an ordinary petrol car: idling, rolling and air by the pace,
/// and what speeding up again after a light or a turn takes. Hills are unknown.
class _EconomicalCost extends RouteCost {
  const _EconomicalCost(super.g);
  static const _light = 10.0;

  /// Millilitres an hour of driving is worth: nobody drives an hour longer
  /// to save a litre.
  static const _hour = 2000.0;

  static double _perMetre(double pace) {
    final kmh = math.max(5.0, pace * 3.6);
    return (80 / kmh + 1.86 + 3.03e-4 * kmh * kmh) / 100 + _hour / kmh / 1000;
  }

  @override
  double get floor => 0.061; // the least of [_perMetre], at about 78 km/h
  @override
  double edge(int e) => g.length(e) * _perMetre(g.pace(e)) + g.lightsOn(e) * _light;

  @override
  double turn(int from, int to, double seconds) =>
      seconds >= turningRound ? seconds * 0.9 : (seconds >= 30 ? 20 : (seconds > 0 ? 8 : 0));
}

/// Counts the traffic lights on every link. [lights]: lat, lon, lat, lon … in
/// 1e-5 degrees. Those of one junction ([junctionLength]) are one.
Uint8List lightsOnLinks(Graph g, List<int> lights) {
  final out = Uint8List(g.edgeCount >> 1);
  if (lights.isEmpty) return out;
  const cell = 60; // units, about 66 m north and 42 m east
  int key(int lat, int lon) => (lat ~/ cell) * 1000000 + lon ~/ cell;
  final at = <int, List<int>>{};
  for (var i = 0; i + 1 < lights.length; i += 2) {
    (at[key(lights[i], lights[i + 1])] ??= []).add(i);
  }
  for (var link = 0; link < out.length; link++) {
    final r = g.road(link * 2);
    final p = g.points(link * 2).toList();
    var gone = 0.0, last = -junctionLength;
    for (var k = 0; k + 1 < p.length; k++) {
      final ay = r.lat[p[k]], ax = r.lon[p[k]], by = r.lat[p[k + 1]], bx = r.lon[p[k + 1]];
      final length = g.metres(ay, ax, by, bx);
      final near = <double>[];
      for (var y = math.min(ay, by) ~/ cell - 1; y <= math.max(ay, by) ~/ cell + 1; y++) {
        for (var x = math.min(ax, bx) ~/ cell - 1; x <= math.max(ax, bx) ~/ cell + 1; x++) {
          for (final i in at[y * 1000000 + x] ?? const <int>[]) {
            final py = (lights[i] - ay) * unitMetres, px = (lights[i + 1] - ax) * g.lonMetres;
            final dy = (by - ay) * unitMetres, dx = (bx - ax) * g.lonMetres;
            final t = length == 0 ? 0.0 : (py * dy + px * dx) / (length * length);
            // At the far end it belongs to the next link or segment.
            if (t < 0 || t >= 1) continue;
            final oy = py - t * dy, ox = px - t * dx;
            if (oy * oy + ox * ox < 36) near.add(gone + t * length);
          }
        }
      }
      near.sort();
      for (final m in near) {
        if (m - last < junctionLength) continue;
        last = m;
        if (out[link] < 255) out[link]++;
      }
      gone += length;
    }
  }
  return out;
}

