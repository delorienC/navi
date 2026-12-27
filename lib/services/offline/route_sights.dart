import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../models.dart';
import '../../route_scenes.dart';
import '../geo_math.dart';
import '../moon.dart';
import '../route_boxes.dart';
import '../scenery.dart';
import '../sun.dart';
import 'graph.dart';
import 'roads.dart';
import 'sight_stop.dart';

/// Finds what comes on the way of a route.
class RouteSights {
  final Graph g;
  final Scenery scenery;
  final SightStops stops;
  final DateTime now;

  /// Only what is seen from the car, and views right at the road where it can halt.
  final bool onlySeen;
  RouteSights(this.g, this.scenery, this.stops, this.now, {required this.onlySeen});

  /// So much of the way on country roads outside the towns makes it a drive over land.
  static const _country = 0.6;

  static bool _seen(SightOnWay s, double off) => switch (s.kind) {
    SightKind.town => false,
    SightKind.view => s.stop == SightStop.halt && off <= SightStops.atIt,
    _ => s.stop == SightStop.pass,
  };

  static const _reach = {
    SightKind.view: 150.0,
    SightKind.castle: 400.0,
    SightKind.town: 450.0,
    SightKind.monument: 400.0,
  };

  SightOnWay onWay(Sight s, RouteResult r) =>
      SightOnWay(kind: s.kind, name: s.name, at: s.at, along: projectOnLine(s.at, r.points, r.cumulative).along);

  RouteScenes of(RouteResult route, List<int> path) {
    // Only where the car drives on roads one can look around on.
    final beside = <int>{};
    final metres = <Land, double>{};
    var gone = 0.0, seen = 0.0, country = 0.0, dark = true, day = false;
    const cell = 600;
    for (final e in path) {
      final kind = g.road(e).type.kind;
      final places = g.places(e, 200), middle = places[places.length ~/ 2];
      final time = now.add(Duration(seconds: (route.duration * gone / math.max(1, route.distance)).round()));
      final here = LatLng(middle.$1 / 1e5, middle.$2 / 1e5), sun = isLight(time, here);
      final light = sun || isMoonlit(time, here);
      day = day || sun;
      dark = dark && !light;
      gone += g.length(e);
      if (kind.isHighway || kind.isRamp) continue;
      for (final (lat, lon) in places) {
        beside.add(lat ~/ cell * 100000 + lon ~/ cell);
      }
      if (!light) continue;
      seen += g.length(e);
      final land = scenery.land(middle.$1, middle.$2);
      metres[land] = (metres[land] ?? 0) + g.length(e);
      if (land != Land.built && land != Land.industry && kind.index <= RoadKind.unclassified.index) {
        country += g.length(e);
      }
    }
    final sights = <SightOnWay>[], line = RouteBoxes(route);
    for (final s in scenery.sights) {
      final y = (s.at.latitude * 1e5).round() ~/ cell, x = (s.at.longitude * 1e5).round() ~/ cell;
      var close = false;
      // A castle over the river is seen from farther off.
      final castle = s.kind == SightKind.castle, rows = castle ? 3 : 1, columns = castle ? 4 : 1;
      for (var i = -rows; i <= rows && !close; i++) {
        for (var j = -columns; j <= columns; j++) {
          close = close || beside.contains((y + i) * 100000 + x + j);
        }
      }
      if (!close) continue;
      final p = line.project(s.at);
      final across = castle && p.offset <= SightStops.farthest && stops.across(p.point, s.at);
      if (!across && p.offset > _reach[s.kind]!) continue;
      final time = now.add(Duration(seconds: (route.duration * p.along / route.distance).round()));
      if (s.kind != SightKind.town && !canSee(time, s.at)) continue;
      // The same place is often on the map twice.
      if (sights.any((o) => o.kind == s.kind && o.name == s.name && distanceMeters(o.at, s.at) < 500)) continue;
      final found = SightOnWay(kind: s.kind, name: s.name, at: s.at, along: p.along, across: across);
      if (onlySeen && !_seen(stops.placed(route, found), p.offset)) continue;
      sights.add(found);
    }
    sights.sort((a, b) => a.along.compareTo(b.along));
    bool much(Land land, double part) => seen > 0 && (metres[land] ?? 0) >= math.max(1500, gone * part);
    return RouteScenes(
      sights: sights,
      country: onlySeen && country >= gone * _country,
      night: dark,
      moonlit: !dark && !day,
      lands: {
        if (much(Land.forest, 0.25)) NiceLand.forest,
        if (much(Land.vineyard, 0.08)) NiceLand.vineyards,
        if (much(Land.water, 0.12)) NiceLand.water,
      },
    );
  }
}
