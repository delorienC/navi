import 'package:latlong2/latlong.dart';

import 'geo_math.dart';
import 'road_class.dart';
import 'speed_limit.dart';

/// Which way along its geometry a road may be driven.
enum WayDirection { both, forward, backward }

/// A road from OpenStreetMap with its speed limit per driving direction.
class SpeedWay {
  final int id;
  final List<LatLng> points;
  final List<double> cumulative;
  final WayDirection direction;

  /// Limit when driving along the geometry.
  final SpeedLimit forward;

  /// Limit when driving against the geometry.
  final SpeedLimit backward;

  /// Motorway, rural road or town road, for the speed limit signs.
  final RoadClass roadClass;

  /// The `highway` tag: "motorway", "motorway_link", "residential" ...
  final String kind;

  /// A public road for cars: no yard, no track, not closed for cars.
  final bool open;

  SpeedWay({
    required this.id,
    required this.points,
    required this.direction,
    required this.forward,
    required this.backward,
    this.roadClass = RoadClass.rural,
    this.open = true,
    this.kind = '',
  }) : cumulative = cumulativeDistances(points);

  /// Builds a way from OSM tags. A way without `maxspeed` gets unknown limits,
  /// so it still hides a tagged parallel road.
  factory SpeedWay.fromTags(int id, List<LatLng> points, Map<String, String> tags) {
    final conditional = (tags['maxspeed:conditional'] ?? '').trim().isNotEmpty;
    SpeedLimit read(String? specific) {
      final limit = parseMaxSpeed(specific ?? tags['maxspeed']);
      return conditional ? limit.asConditional() : limit;
    }

    return SpeedWay(
      id: id,
      points: points,
      direction: _direction(tags),
      forward: read(tags['maxspeed:forward']),
      backward: read(tags['maxspeed:backward']),
      roadClass: roadClassFromTags(tags),
      open: _open(tags),
      kind: tags['highway'] ?? '',
    );
  }

  static const _ranks = {
    'motorway': 9,
    'trunk': 8,
    'primary': 7,
    'secondary': 6,
    'tertiary': 5,
    'unclassified': 4,
    'residential': 3,
    'living_street': 2,
    'service': 1,
    'track': 1,
  };

  /// How big the road is; exits and slip roads count below every real road
  /// they leave, 0 is unknown.
  int get rank => isSlipRoad ? 2 : _ranks[kind] ?? 0;

  /// An exit, a ramp or another road between two roads.
  bool get isSlipRoad => kind.endsWith('_link');

  /// The points in the order they are driven; those of a road for both ways as they are.
  List<LatLng> get line => direction == WayDirection.backward ? points.reversed.toList() : points;

  static const _closed = {'no', 'private', 'agricultural', 'forestry', 'delivery', 'customers'};

  static bool _open(Map<String, String> tags) =>
      !const {'service', 'track', 'busway', 'escape', 'rest_area', 'services'}.contains(tags['highway']) &&
      !_closed.contains(tags['motor_vehicle'] ?? tags['vehicle'] ?? tags['access']);

  static WayDirection _direction(Map<String, String> tags) {
    switch (tags['oneway']) {
      case 'yes' || 'true' || '1':
        return WayDirection.forward;
      case '-1' || 'reverse':
        return WayDirection.backward;
      case 'no':
        return WayDirection.both;
    }
    final implicit =
        tags['highway'] == 'motorway' ||
        tags['highway'] == 'motorway_link' ||
        tags['junction'] == 'roundabout' ||
        tags['junction'] == 'circular';
    return implicit ? WayDirection.forward : WayDirection.both;
  }
}

/// A way and the limit that applies in the direction of travel.
class SpeedMatch {
  final SpeedWay way;
  final SpeedLimit limit;
  final double offset;

  /// Driven along the geometry of [way], not against it.
  final bool forward;
  const SpeedMatch(this.way, this.limit, this.offset, {this.forward = true});
}

/// Pure lookup from a position and heading to the road being driven.
class SpeedWayIndex {
  /// Farthest a position may be from a road and still belong to it.
  static const double maxOffset = 25;

  /// Largest gap between driving direction and road direction.
  static const double maxHeadingGap = 60;

  /// A previously matched way keeps the match unless another is this much closer.
  static const double stickMargin = 8;

  final Map<int, SpeedWay> _ways = {};

  /// The roads known now.
  Iterable<SpeedWay> get ways => _ways.values;

  int get length => _ways.length;

  /// Keeps exactly [ways].
  void replaceAll(Iterable<SpeedWay> ways) {
    _ways.clear();
    addAll(ways);
  }

  void addAll(Iterable<SpeedWay> ways) {
    for (final w in ways) {
      _ways[w.id] = w;
    }
  }

  /// Best way for [position] driving towards [heading] degrees (null if
  /// unknown), or null if no way fits. Without a heading, a road with
  /// different limits per direction gives an unknown limit.
  ///
  /// OpenStreetMap cuts a road into many ways. Where the way driven ([prefer])
  /// ends, an exit or a side street often lies nearer than the next way of the
  /// same road: the road driven keeps the match, unless the smaller one is
  /// [margin] closer.
  SpeedMatch? match(LatLng position, double? heading, {SpeedWay? prefer, double margin = stickMargin}) {
    SpeedMatch? best, preferred, sameKind;
    for (final way in _ways.values) {
      final m = _matchWay(way, position, heading);
      if (m == null) continue;
      if (way.id == prefer?.id) preferred = m;
      if (prefer != null &&
          prefer.rank > 0 &&
          way.kind == prefer.kind &&
          m.offset < (sameKind?.offset ?? double.infinity)) {
        sameKind = m;
      }
      if (best == null || m.offset < best.offset) best = m;
    }
    if (best == null) return null;
    if (preferred != null && preferred.offset <= best.offset + margin) return preferred;
    if (sameKind != null && best.way.rank < prefer!.rank && sameKind.offset <= best.offset + margin) return sameKind;
    return best;
  }

  /// The longest stretch without a value that is bridged (m).
  static const longestGap = 200.0;

  /// True if [at] is a short piece without a value and the same road goes on
  /// behind it with [limit]: the map forgot the piece, the limit did not end.
  bool isGap(SpeedMatch at, SpeedLimit limit) {
    var way = at.way, forward = at.forward, length = 0.0;
    final seen = <int>{};
    while (seen.add(way.id)) {
      length += way.cumulative.last;
      if (length > longestGap || way.points.length < 2) return false;
      final line = forward ? way.points : way.points.reversed.toList();
      final end = line.last, course = bearingDegrees(line[line.length - 2], end);
      ({SpeedWay way, bool forward})? blank;
      for (final w in _ways.values) {
        if (w.kind != way.kind || w.points.length < 2 || seen.contains(w.id)) continue;
        for (final along in const [true, false]) {
          if (w.direction == (along ? WayDirection.backward : WayDirection.forward)) continue;
          final a = along ? w.points.first : w.points.last;
          final b = along ? w.points[1] : w.points[w.points.length - 2];
          if (distanceMeters(a, end) > 3 || angleBetween(course, bearingDegrees(a, b)) > maxHeadingGap) continue;
          final next = along ? w.forward : w.backward;
          if (next == limit) return true;
          if (next == SpeedLimit.unknown) blank = (way: w, forward: along);
        }
      }
      if (blank == null) return false;
      way = blank.way;
      forward = blank.forward;
    }
    return false;
  }

  SpeedMatch? _matchWay(SpeedWay way, LatLng position, double? heading) {
    if (heading == null) {
      final p = projectOnLine(position, way.points, way.cumulative);
      if (p.offset > maxOffset) return null;
      final limit = way.forward == way.backward ? way.forward : SpeedLimit.unknown;
      return SpeedMatch(way, limit, p.offset);
    }
    SpeedMatch? out;
    if (way.direction != WayDirection.backward) {
      final p = projectOnLine(position, way.points, way.cumulative, heading: heading, maxHeadingGap: maxHeadingGap);
      if (p.offset <= maxOffset) out = SpeedMatch(way, way.forward, p.offset);
    }
    if (way.direction != WayDirection.forward) {
      final p = projectOnLine(
        position,
        way.points,
        way.cumulative,
        heading: (heading + 180) % 360,
        maxHeadingGap: maxHeadingGap,
      );
      if (p.offset <= maxOffset && (out == null || p.offset < out.offset)) {
        out = SpeedMatch(way, way.backward, p.offset, forward: false);
      }
    }
    return out;
  }
}
