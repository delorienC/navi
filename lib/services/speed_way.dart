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
    );
  }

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
    final implicit = tags['highway'] == 'motorway' ||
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
  const SpeedMatch(this.way, this.limit, this.offset);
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
  SpeedMatch? match(LatLng position, double? heading, {int? preferWayId}) {
    SpeedMatch? best;
    SpeedMatch? preferred;
    for (final way in _ways.values) {
      final m = _matchWay(way, position, heading);
      if (m == null) continue;
      if (way.id == preferWayId) preferred = m;
      if (best == null || m.offset < best.offset) best = m;
    }
    if (preferred != null && best != null && preferred.offset <= best.offset + stickMargin) {
      return preferred;
    }
    return best;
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
      final p = projectOnLine(position, way.points, way.cumulative,
          heading: heading, maxHeadingGap: maxHeadingGap);
      if (p.offset <= maxOffset) out = SpeedMatch(way, way.forward, p.offset);
    }
    if (way.direction != WayDirection.forward) {
      final p = projectOnLine(position, way.points, way.cumulative,
          heading: (heading + 180) % 360, maxHeadingGap: maxHeadingGap);
      if (p.offset <= maxOffset && (out == null || p.offset < out.offset)) {
        out = SpeedMatch(way, way.backward, p.offset);
      }
    }
    return out;
  }
}
