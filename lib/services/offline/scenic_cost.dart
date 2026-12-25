import 'dart:math' as math;
import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import '../../route_scenes.dart';
import '../moon.dart';
import '../scenery.dart';
import 'graph.dart';
import 'roads.dart';
import 'route_cost.dart';
import 'search.dart';

/// How nice the drive over a link is, from 0 to 1: the land beside it, the
/// road and the sights. In the dark without a bright moon only old towns with their lights count.
class SceneScore {
  final Graph g;
  final Scenery _scenery;

  /// Whether it is light when the car is at a place.
  final bool Function(LatLng at) _light;
  final Float32List _known;
  final _sights = <int, bool>{}; // the cells beside a sight; true: a town

  SceneScore(this.g, this._scenery, this._light)
      : _known = Float32List(g.edgeCount >> 1)..fillRange(0, g.edgeCount >> 1, -1) {
    for (final s in _scenery.sights) {
      final y = (s.at.latitude * 1e5).round() ~/ _cell, x = (s.at.longitude * 1e5).round() ~/ _cell;
      for (var i = -1; i <= 1; i++) {
        for (var j = -1; j <= 1; j++) {
          final key = (y + i) * 100000 + x + j;
          _sights[key] = s.kind == SightKind.town || (_sights[key] ?? false);
        }
      }
    }
  }

  static const _cell = 250; // units: about 280 m north, 180 m east

  double of(int edge) {
    final known = _known[edge >> 1];
    return known >= 0 ? known : _known[edge >> 1] = _score(edge);
  }

  static double _road(RoadKind kind) => switch (kind) {
        RoadKind.motorway || RoadKind.motorwayLink => 0.1,
        RoadKind.trunk || RoadKind.trunkLink => 0.3,
        RoadKind.primary || RoadKind.primaryLink => 0.85,
        RoadKind.secondary || RoadKind.secondaryLink || RoadKind.tertiary || RoadKind.tertiaryLink => 1,
        RoadKind.livingStreet || RoadKind.service => 0.2,
        _ => 0.6,
      };

  static double _land(Land land) => switch (land) {
        Land.vineyard || Land.scenic => 1,
        Land.water => 0.95,
        Land.forest => 0.55,
        Land.meadow => 0.5,
        Land.open => 0.3,
        Land.built => 0.1,
        Land.industry => 0,
      };

  double _score(int edge) {
    final places = g.places(edge, 250).toList(), middle = places[places.length ~/ 2];
    final light = _light(LatLng(middle.$1 / 1e5, middle.$2 / 1e5));
    var sum = 0.0, many = 0;
    bool? sight;
    final step = places.length ~/ 8 + 1;
    for (var k = 0; k < places.length; k += step) {
      final (lat, lon) = places[k];
      sum += light ? _land(_scenery.land(lat, lon)) : 0.1;
      many++;
      final here = _sights[lat ~/ _cell * 100000 + lon ~/ _cell];
      if (here != null && (light || here)) sight = here || (sight ?? false);
    }
    final kind = g.road(edge).type.kind;
    final land = sum / many;
    return (sight != null && land < 0.95 ? 0.95 : land) * _road(kind);
  }
}

/// Seconds, dearer the less there is to see: [weight] says how much. Squared,
/// so that dull stretches (the motorway) count far more than half nice ones.
class ScenicCost extends RouteCost {
  final SceneScore score;
  final double weight;

  /// Scenery counts on this part of the way only (0 the start, 1 the goal);
  /// before and after it the car takes the fastest roads.
  final (double, double)? part;
  final LatLng? from, to;
  const ScenicCost(super.g, this.score, this.weight) : part = null, from = null, to = null;
  const ScenicCost.part(super.g, this.score, this.weight, this.part, this.from, this.to);

  bool _counts(int e) {
    final p = part, a = from, b = to;
    if (p == null || a == null || b == null) return true;
    final k = g.keyOfNode(g.head(e)), lat = k ~/ 100000000, lon = k % 100000000;
    double far(LatLng q) => g.metres(lat, lon, (q.latitude * 1e5).round(), (q.longitude * 1e5).round());
    final gone = far(a), left = far(b), at = gone + left == 0 ? 0 : gone / (gone + left);
    return at >= p.$1 && at <= p.$2;
  }
  @override
  double get floor => 3.6 / 130;
  @override
  double edge(int e) {
    if (!_counts(e)) return g.time(e);
    final dull = 1 - score.of(e);
    return g.time(e) * (1 + weight * dull * dull);
  }

  /// Turning costs more than time, or the way zigzags from sight to sight.
  @override
  double turn(int from, int to) {
    final cost = turnCost(g, from, to);
    return cost >= 6 ? cost + 15 : cost;
  }
}

/// Whether the land can be seen at a place, when the car drives from [a] to [b]
/// in [seconds] from [now] on: by the sun or the moon, asked for [_steps] parts
/// of the way.
bool Function(LatLng) lightOnTheWay(LatLng a, LatLng b, DateTime now, double seconds) {
  final parts = [
    for (var i = 0; i <= _steps; i++)
      canSee(now.add(Duration(seconds: (seconds * i / _steps).round())), i * 2 < _steps ? a : b)
  ];
  if (parts.every((p) => p == parts.first)) return (_) => parts.first;
  double far(LatLng p, LatLng q) {
    final y = p.latitude - q.latitude, x = (p.longitude - q.longitude) * 0.64;
    return math.sqrt(y * y + x * x);
  }

  return (p) {
    final gone = far(p, a), left = far(p, b);
    return parts[gone + left == 0 ? 0 : (gone / (gone + left) * _steps).round()];
  };
}

const _steps = 50;
