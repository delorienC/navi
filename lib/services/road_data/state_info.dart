import 'dart:convert';

import 'package:latlong2/latlong.dart';

import '../geo_math.dart';

/// One German state as the app knows it without asking any server.
class StateInfo {
  final String id, name;

  /// Size of its road file and of the one with the land for the own map, in
  /// bytes when the app was built (0: unknown, or there is none).
  final int roads, land;
  final List<List<LatLng>> outline;
  StateInfo(this.id, this.name, this.roads, this.outline, {this.land = 0});

  /// Both files together.
  int get size => roads + land;

  /// The list of tool/build_roads.py (states.json); empty if it is broken.
  static List<StateInfo> parse(String text) {
    try {
      return [
        for (final s in (jsonDecode(text) as Map)['states'] as List)
          StateInfo(s['id'] as String, s['name'] as String, (s['size'] as num).toInt(), [
            for (final ring in s['outline'] as List)
              [for (final p in ring as List) LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble())],
          ], land: (s['land'] as num? ?? 0).toInt()),
      ];
    } catch (_) {
      // an unreadable list counts as empty
      return const [];
    }
  }

  bool contains(LatLng p) {
    var hit = false;
    for (final ring in outline) {
      for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
        final a = ring[i], b = ring[j];
        if ((a.latitude > p.latitude) != (b.latitude > p.latitude) &&
            p.longitude <
                (b.longitude - a.longitude) * (p.latitude - a.latitude) / (b.latitude - a.latitude) + a.longitude) {
          hit = !hit;
        }
      }
    }
    return hit;
  }
}

/// Points of a route are looked at this far apart (m).
const _step = 1000.0;

/// The states missing for a drive along [line], in the order they are reached.
/// A place also covered by a state in [have] needs nothing: cells on a border
/// are in both files.
List<String> statesAlong(List<StateInfo> states, List<LatLng> line, Set<String> have) {
  final need = <String>[];
  void look(LatLng p) {
    final here = [
      for (final s in states)
        if (s.contains(p)) s,
    ]..sort((a, b) => a.size.compareTo(b.size));
    if (here.isEmpty || here.any((s) => have.contains(s.id) || need.contains(s.id))) return;
    need.add(here.first.id);
  }

  if (line.isEmpty) return need;
  look(line.first);
  var since = 0.0;
  for (var i = 1; i < line.length; i++) {
    final a = line[i - 1], b = line[i];
    final length = distanceMeters(a, b);
    for (var at = _step - since; at <= length; at += _step) {
      final t = at / length;
      look(LatLng(a.latitude + t * (b.latitude - a.latitude), a.longitude + t * (b.longitude - a.longitude)));
    }
    since = (since + length) % _step;
  }
  look(line.last);
  return need;
}
