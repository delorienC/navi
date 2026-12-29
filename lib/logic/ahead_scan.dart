import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geo_math.dart';
import '../services/route_speed_limits.dart';
import '../services/speed_limit.dart';
import '../services/town_gate.dart';
import '../traffic_models.dart';
import 'accident_jam.dart';
import 'ahead_tracker.dart';
import 'game/road_sign.dart';
import 'game/sign_kind.dart';
import 'remembered_limits.dart';
import 'road_report.dart';
import 'way_ahead.dart';

/// Finds the places ahead on the route that are worth a hint.
class AheadScan {
  /// Distance of the samples on the route, fixed along the route so a place
  /// keeps its key from fix to fix.
  static const step = 25.0;

  /// Places nearer than this are as good as reached.
  static const minAhead = 15.0;

  /// A report this far from the route is not on it.
  static const nearRoute = 40.0;

  final _cache = <int, int?>{}; // sample -> limit in km/h, null unknown
  int _cachedWays = -1;
  RouteSpeedLimits? _cachedFor;

  static String _key(String prefix, LatLng p) =>
      '$prefix:${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';

  int? _limitAt(RouteSpeedLimits limits, RouteResult route, int k) {
    if (!identical(_cachedFor, limits) || _cachedWays != limits.loadedWays) {
      _cache.clear(); // more roads loaded: unknown ones may be known now
      _cachedFor = limits;
      _cachedWays = limits.loadedWays;
    }
    if (_cache.containsKey(k)) return _cache[k];
    final s = k * step;
    final here = pointAlong(route.points, route.cumulative, s);
    final next = pointAlong(route.points, route.cumulative, s + 15);
    final l = limits.limitAt(here, bearingDegrees(here, next));
    final v = l.kind == SpeedLimitKind.value && l.showable ? l.kmh : null;
    _cache[k] = v;
    return v;
  }

  /// Lower limits of the map ahead (with [higher] the higher ones, too), within [horizon] metres. [current] is the
  /// limit in force (null: unknown). A change counts when the next sample
  /// agrees, so one stray road does not make a hint.
  List<AheadSpot> mapLimits({
    required RouteSpeedLimits limits,
    required RouteResult route,
    required double along,
    required double horizon,
    required int? current,
    bool higher = false,
  }) {
    final out = <AheadSpot>[];
    var prev = current;
    final first = (along / step).floor() + 1;
    final last = ((along + horizon) / step).ceil();
    for (var k = first; k <= last; k++) {
      if (k * step >= route.lineLength) break;
      final v = _limitAt(limits, route, k);
      if (v == null || v == prev) continue;
      if (_limitAt(limits, route, k + 1) != v) continue;
      // Without a known limit now the first one found is only the baseline:
      // at the start of a drive it would say a limit the car already drives.
      final lower = prev != null && (higher || v < prev), from = prev;
      prev = v;
      if (!lower || k * step - along < minAhead) continue;
      final at = pointAlong(route.points, route.cumulative, k * step);
      out.add(AheadSpot(_key('limit', at), AheadKind.limit, k * step, kmh: v, from: from));
    }
    return out;
  }

  /// Own limits remembered from earlier drives that begin ahead.
  List<AheadSpot> remembered(List<RememberedStretch> stretches, double along, int? current, {bool higher = false}) {
    final out = <AheadSpot>[];
    for (final s in stretches) {
      if (s.start - along < minAhead) continue;
      final kmh = s.trail.kmh;
      final at = s.trail.from;
      if (at == null) continue;
      if (kmh < 0) {
        if (current != null) out.add(AheadSpot(_key('own', at), AheadKind.limitEnds, s.start, own: true));
      } else if (higher || current == null || kmh < current) {
        out.add(AheadSpot(_key('own', at), AheadKind.limit, s.start, kmh: kmh, own: true, from: current));
      }
    }
    return out;
  }

  /// The key of the hint for the sign [s].
  static String junctionKey(RoadSign s) => 'junction:${s.id}';

  /// Saved "Vorfahrt" signs that lie ahead on the route in the direction of
  /// travel: a road joins there, so someone may come out of it.
  List<AheadSpot> junctions(List<RoadSign> signs, RouteResult route, double along) {
    final out = <AheadSpot>[];
    for (final s in signs) {
      if (s.kind != SignKind.priority) continue;
      final p = projectOnLine(s.at, route.points, route.cumulative);
      if (p.offset > WayAhead.beside || p.along - along < minAhead) continue;
      final a = pointAlong(route.points, route.cumulative, p.along);
      final b = pointAlong(route.points, route.cumulative, p.along + 15);
      if (distanceMeters(a, b) < 1 || !RoadSign.sameWay(s.bearing, bearingDegrees(a, b))) continue;
      out.add(AheadSpot(junctionKey(s), AheadKind.junction, p.along));
    }
    return out;
  }

  /// Town borders of the driver ahead on the route: where the route runs into
  /// a town the 50 begins; where it runs out of a town the limit ends (only
  /// when a town holds now). Borders across the route do not count.
  List<AheadSpot> townGates(
    List<TownGate> gates,
    RouteResult route,
    double along,
    int? current, {
    required bool inTown,
    bool higher = false,
  }) {
    final out = <AheadSpot>[];
    for (final g in gates) {
      final p = projectOnLine(g.at, route.points, route.cumulative);
      if (p.offset > nearRoute || p.along - along < minAhead) continue;
      final a = pointAlong(route.points, route.cumulative, p.along);
      final b = pointAlong(route.points, route.cumulative, p.along + 15);
      if (distanceMeters(a, b) < 1) continue;
      final course = bearingDegrees(a, b);
      final into = angleBetween(course, g.inward) <= 60;
      final out_ = angleBetween(course, (g.inward + 180) % 360) <= 60;
      final key = 'gate:${g.key}';
      if (into && !inTown && (higher || current == null || 50 < current)) {
        out.add(AheadSpot(key, AheadKind.limit, p.along, kmh: 50, own: true, from: current));
      } else if (out_ && inTown) {
        out.add(AheadSpot(key, AheadKind.limitEnds, p.along, own: true));
      }
    }
    return out;
  }

  /// Roadworks, closures and jams of the driver ahead on the route.
  List<AheadSpot> reports(Iterable<RoadReport> reports, RouteResult route, double along) {
    final out = <AheadSpot>[];
    for (final r in reports) {
      final p = projectOnLine(r.position, route.points, route.cumulative);
      if (p.offset > nearRoute || p.along - along < minAhead) continue;
      final b = r.bearing;
      if (b != null) {
        final here = pointAlong(route.points, route.cumulative, p.along);
        final next = pointAlong(route.points, route.cumulative, p.along + 15);
        if (distanceMeters(here, next) > 1 && angleBetween(b, bearingDegrees(here, next)) > 60) continue;
      }
      final kind = switch (r.kind) {
        ReportKind.roadworks => AheadKind.roadworks,
        ReportKind.closure => AheadKind.closure,
        ReportKind.jam => AheadKind.jam,
      };
      out.add(AheadSpot('rp:${r.id}', kind, p.along, kmh: r.kmh, own: true));
    }
    return out;
  }

  /// Reports of the Autobahn API ahead (the ones the driver did not dismiss).
  /// An accident and its jam are one place: "accident ahead" or "jam with
  /// accident", not two.
  List<AheadSpot> traffic(List<RouteTrafficEvent> events, double along) {
    final out = <AheadSpot>[];
    final merged = <String>{};
    for (final a in accidentJams(events)) {
      merged.add(a.accident.event.id);
      final jamId = a.jam?.event.id;
      if (jamId != null) merged.add(jamId);
      if (a.alongStart - along < minAhead) continue;
      out.add(AheadSpot('tr:acc:${a.key}', a.hasJam ? AheadKind.jamAccident : AheadKind.accident, a.alongStart));
    }
    for (final e in events) {
      if (merged.contains(e.event.id) || e.event.future || e.alongStart - along < minAhead) continue;
      final kind = switch (e.event.kind) {
        TrafficKind.roadworks => AheadKind.roadworks,
        TrafficKind.closure => AheadKind.closure,
        TrafficKind.jam => AheadKind.jam,
        _ => null,
      };
      if (kind == null) continue;
      out.add(AheadSpot('tr:${e.event.id}', kind, e.alongStart));
    }
    return out;
  }
}
