import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../geo_math.dart';
import '../road_data/road_packs.dart';
import 'roads.dart';

/// Which roads a calculation gets: [near] metres around the stops all of them,
/// farther away the bigger ones (with [all] every street), and only from cells
/// through which a way no longer than [stretch] times the straight line (plus
/// [spare] metres) leads.
typedef Reach = ({double near, double stretch, double spare, bool all});

/// A cell of the road files by row and column; [close]: near a stop.
typedef _Cell = ({int y, int x, bool close});

/// Reads the roads around the way over [stops].
///
/// Measured on a phone (2026-12-26): four isolates that read together were not
/// sooner done than this one.
RoadSet roadsAround(RoadPacks pack, List<LatLng> stops, Reach reach) {
  final set = RoadSet();
  for (final c in _cells(stops, reach)) {
    final found = pack.at(c.y, c.x);
    if (found == null) continue;
    set.add(
      found.$1,
      found.$1.rawAt(found.$2),
      (kind) => c.close || kind.isMajor || (reach.all && kind.index <= RoadKind.residential.index),
    );
  }
  return set;
}

List<_Cell> _cells(List<LatLng> stops, Reach reach) {
  final legs = [
    for (var i = 0; i + 1 < stops.length; i++)
      (stops[i], stops[i + 1], distanceMeters(stops[i], stops[i + 1]) * reach.stretch + reach.spare),
  ];
  var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
  for (final p in stops) {
    south = math.min(south, p.latitude);
    north = math.max(north, p.latitude);
    west = math.min(west, p.longitude);
    east = math.max(east, p.longitude);
  }
  final widest = legs.fold(0.0, (m, l) => math.max(m, l.$3));
  final dLat = widest / 2 / 111195, dLon = widest / 2 / 70000;
  final out = <_Cell>[];
  for (var y = ((south - dLat) * 100).floor(); y <= ((north + dLat) * 100).floor(); y++) {
    final lat = (y + 0.5) * 0.01, wide = 111195 * math.cos(lat * math.pi / 180);
    for (var x = ((west - dLon) / 0.015).floor(); x <= ((east + dLon) / 0.015).floor(); x++) {
      final lon = (x + 0.5) * 0.015;
      // Plain geometry: this is asked for a hundred thousand cells.
      double far(LatLng p) {
        final dy = (p.latitude - lat) * 111195, dx = (p.longitude - lon) * wide;
        return math.sqrt(dy * dy + dx * dx);
      }

      if (!legs.any((l) => far(l.$1) + far(l.$2) <= l.$3)) continue;
      out.add((y: y, x: x, close: stops.any((p) => far(p) <= reach.near)));
    }
  }
  return out;
}
