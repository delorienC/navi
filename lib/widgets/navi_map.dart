import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/geo_math.dart';
import '../logic/map_view.dart';
import '../logic/detour.dart';
import '../logic/navi_controller.dart';
import '../logic/speed_watch.dart';
import '../logic/road_report.dart';
import '../services/api_config.dart';
import '../services/map_tiles.dart';
import '../traffic_models.dart';
import 'palette.dart';
import 'own_mark.dart';
import 'report_marker.dart';
import 'sign_marks_layer.dart';
import 'town_gates_layer.dart';
import 'traffic_symbols.dart';
import 'user_marker.dart';

const _altGrey = Color(0xFF9AA0A6);

/// Most report symbols on the map at once.
const maxTrafficSymbols = 120;

/// The map with route, destination pin and own position.
class NaviMap extends StatelessWidget {
  final NaviController controller;
  final MapController mapController;
  final VoidCallback onReady;
  final void Function(MapCamera camera, bool byGesture) onMoved;
  final VoidCallback onTap;
  final void Function(RouteTrafficEvent report) onTrafficTap;

  /// How the tiles look (blass, normal, Nacht).
  final MapStyle style;

  const NaviMap({
    super.key,
    required this.controller,
    required this.mapController,
    required this.onReady,
    required this.onMoved,
    required this.onTap,
    required this.onTrafficTap,
    this.style = MapStyle.pale,
  });

  Widget _tiles() {
    final tiles = TileLayer(
      urlTemplate: ApiConfig.tileUrl,
      userAgentPackageName: ApiConfig.packageName,
      maxNativeZoom: 19,
      tileProvider: MapTiles.shared.provider,
      reset: MapTiles.shared.reset,
    );
    final matrix = mapStyleMatrix(style);
    if (matrix == null) return tiles;
    return ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: tiles);
  }

  /// While driving only the reports on the way; roadworks the car is in always.
  bool _concerns(RoadReport w) {
    final c = controller;
    if (!c.navigating && !c.free.active || w.open || w.ahead) return true;
    final end = w.end;
    return c.way.ahead(w.position, w.bearing, within: 40) != null ||
        (end != null && c.way.ahead(end, w.bearing, within: 40) != null);
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final r = c.route;
    final polylines = <Polyline>[];
    if (!c.navigating) {
      for (var i = 0; i < c.routes.length; i++) {
        if (i == c.selected) continue;
        polylines.add(Polyline(
          points: c.routes[i].points,
          strokeWidth: 6,
          color: _altGrey,
          borderStrokeWidth: 2,
          borderColor: Colors.white,
        ));
      }
    }
    // Off the route the old line is gone at once: no second line beside the new one.
    final left = c.navigating && (c.nav?.offRoute ?? false);
    if (r != null && !left) {
      // The ways round at the next junctions, under the route: thinner and
      // lighter. No line there means: no way round (colours by Susi).
      if (c.navigating) {
        final dark = style == MapStyle.night;
        for (final line in c.sideRoads.ahead(c.along)) {
          polylines.add(Polyline(
            points: line,
            strokeWidth: 5,
            color: dark ? const Color(0xFFA6C8FF) : const Color(0xFF8AB4F8),
            borderStrokeWidth: 1.5,
            borderColor: dark ? const Color(0xFF2F5FA8) : const Color(0xFF4A86D8),
          ));
        }
      }
      polylines.add(Polyline(
        points: r.points,
        strokeWidth: 8,
        color: routeBlue,
        borderStrokeWidth: 2.5,
        borderColor: const Color(0xFF0D47A1),
      ));
    }

    // Roadworks of the driver: a dashed amber line up to the mark while they
    // go on, from the mark to their end once ended; only along the route.
    final reports = [for (final w in c.reports.all) if (_concerns(w)) w];
    for (final w in reports.where((x) => x.kind == ReportKind.roadworks)) {
      final line = roadworksLine(w, r);
      if (line.length < 2) continue;
      polylines.add(Polyline(
        points: line,
        strokeWidth: 6,
        color: warnAmber,
        pattern: StrokePattern.dashed(segments: const [14, 10]),
      ));
    }

    final nav = c.nav;
    final me = c.navigating && nav != null && !nav.offRoute ? nav.snappedPosition : c.me;
    final dest = c.dest;

    return FlutterMap(
      mapController: mapController,
      options: MapOptions(
        initialCenter: const LatLng(51.1657, 10.4515), // middle of Germany
        initialZoom: 6,
        maxZoom: 19,
        // What a missing tile leaves free (Susi).
        backgroundColor: style == MapStyle.night ? const Color(0xFF1F2328) : const Color(0xFFE8EAED),
        minZoom: 3,
        onMapReady: onReady,
        onLongPress: (_, point) => c.setDestinationAt(point),
        onTap: (_, _) => onTap(),
        onPositionChanged: onMoved,
      ),
      children: [
        _tiles(),
        PolylineLayer(polylines: polylines),
        // Signs only while navigating or driving: nothing is computed otherwise.
        if (c.navigating || c.free.active) ...[
          // Only what stands on the way of the car, in its direction.
          TownGatesLayer(gates: [
            for (final g in c.limits.townGates)
              if (c.way.holds(g.at, g.inward) || c.way.holds(g.at, (g.inward + 180) % 360)) g
          ], heading: c.heading),
          if (c.game.on) SignMarksLayer(signs: [for (final s in c.game.signs) if (c.way.holds(s.at, s.bearing)) s]),
          OwnMarksLayer(marks: [for (final m in c.limits.marks) if (m.current || c.way.holds(m.at, m.bearing)) m]),
        ],
        MarkerLayer(markers: [
          for (final r in c.traffic.ahead(c.along, withDismissed: true).take(maxTrafficSymbols))
            Marker(
              point: r.event.position,
              rotate: true, // signs stay upright on a turned map
              width: 48,
              height: 48,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTrafficTap(r),
                child: Center(child: TrafficSymbol(kind: r.event.accident ? TrafficKind.accident : r.event.kind, size: 44)),
              ),
            ),
          for (final w in reports)
            Marker(
              point: w.position,
              rotate: true,
              width: reportMarkerSize + 8,
              height: reportMarkerSize + 8,
              child: ReportMarker(
                report: w,
                distance: w.ahead && c.me != null ? distanceMeters(c.me!, w.position) : null,
                onTap: () => askLiftReport(context, c, w),
              ),
            ),
          if (dest != null && !(nav?.arrived ?? false))
            Marker(
              point: dest.location,
              width: 44,
              height: 44,
              alignment: Alignment.topCenter,
              rotate: true,
              child: const Icon(Icons.location_on, color: Color(0xFFEA4335), size: 44),
            ),
          if (me != null)
            Marker(
              point: me,
              width: c.heading != null ? 34 : 22,
              height: c.heading != null ? 34 : 22,
              child: UserMarker(heading: c.heading, navigating: c.navigating),
            ),
        ]),
      ],
    );
  }
}
