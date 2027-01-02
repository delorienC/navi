import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/geo_math.dart';
import '../logic/map_view.dart';
import '../logic/works_line.dart';
import '../logic/navi_controller.dart';
import '../logic/road_report.dart';
import '../services/api_config.dart';
import '../services/map_tiles.dart';
import '../services/own_map/map_palette.dart';
import '../traffic_models.dart';
import 'app_theme.dart';
import 'drive_glide.dart';
import 'map_signs.dart';
import 'other_routes_layer.dart';
import 'palette.dart';
import 'parking_list.dart';
import 'parking_ways_layer.dart';
import 'report_marker.dart';
import 'sights_layer.dart';
import 'sign_dots_layer.dart';
import 'traffic_sheet.dart';
import 'traffic_symbols.dart';

/// Most report symbols on the map at once.
const maxTrafficSymbols = 120;

/// The nearest reports to draw; mere warnings first, so that they never cover
/// a jam, an accident or a closure.
List<RouteTrafficEvent> trafficMarks(List<RouteTrafficEvent> ahead) {
  final near = ahead.take(maxTrafficSymbols);
  bool minor(RouteTrafficEvent e) => e.event.kind == TrafficKind.hazard;
  return [...near.where(minor), ...near.where((e) => !minor(e))];
}

/// The map with route, destination pin and own position.
class NaviMap extends StatelessWidget {
  final NaviController controller;
  final MapController mapController;
  final VoidCallback onReady;
  final void Function(MapCamera camera, bool byGesture) onMoved;
  final VoidCallback onTap;
  final void Function(RouteTrafficEvent report) onTrafficTap;

  /// How the tiles look by day (blass, normal).
  final MapStyle style;

  /// Show where signs stand.
  final bool signDots;

  /// True while the map is dark.
  final ValueListenable<bool>? night;

  /// Moves the own position smoothly while driving.
  final DriveGlide? glide;

  const NaviMap({
    super.key,
    required this.controller,
    required this.mapController,
    required this.onReady,
    required this.onMoved,
    required this.onTap,
    required this.onTrafficTap,
    this.style = MapStyle.pale,
    this.signDots = true,
    this.night,
    this.glide,
  });

  Widget _tiles(bool night) {
    final tiles = TileLayer(
      key: ValueKey(night), // other pictures: load them anew
      urlTemplate: ApiConfig.tileUrl,
      userAgentPackageName: ApiConfig.packageName,
      maxNativeZoom: 19,
      tileProvider: night ? MapTiles.shared.nightProvider : MapTiles.shared.provider,
      reset: MapTiles.shared.reset,
    );
    final matrix = night ? null : mapStyleMatrix(style);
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
    final night = this.night;
    if (night == null) return _map(context, false);
    return ValueListenableBuilder(
      valueListenable: night,
      builder: (context, dark, _) => AnnotatedRegion<SystemUiOverlayStyle>(
        // The clock and the battery stand on the map.
        value: systemBarsFor(dark ? Brightness.dark : Brightness.light),
        child: _map(context, dark),
      ),
    );
  }

  Widget _map(BuildContext context, bool dark) {
    final c = controller;
    final r = c.route;
    final polylines = <Polyline>[];
    // Off the route the old line is gone at once: no second line beside the new one.
    final left = c.navigating && (c.nav?.offRoute ?? false);
    if (r != null && !left) {
      // The ways round at the next junctions, under the route: thinner and
      // lighter. No line there means: no way round.
      if (c.navigating && !c.parkWays.on) {
        for (final line in c.sideRoads.ahead(c.along)) {
          polylines.add(
            Polyline(
              points: line,
              strokeWidth: 5,
              color: dark ? const Color(0xFFA6C8FF) : const Color(0xFF8AB4F8),
              borderStrokeWidth: 1.5,
              borderColor: dark ? const Color(0xFF2F5FA8) : const Color(0xFF4A86D8),
            ),
          );
        }
      }
      polylines.addAll(parkingLines(c.parkWays, dark));
      // Along a grey way the route to the goal stays blue.
      final blue = c.parkWays.followed == null || c.parkWays.roaming ? r : c.parkWays.home;
      if (blue != null) {
        polylines.add(
          Polyline(
            // What is driven goes. The arrow glides after the last fix: a second more stays.
            points: c.navigating && identical(blue, r)
                ? restOfLine(r.points, r.cumulative, c.along - c.speed)
                : blue.points,
            strokeWidth: 8,
            color: routeBlue,
            borderStrokeWidth: 2.5,
            borderColor: const Color(0xFF0D47A1),
          ),
        );
      }
      if (!c.parkWays.roaming) polylines.addAll(parkingLines(c.parkWays, dark, driven: true));
    }

    // Roadworks of the driver: a dashed amber line from their mark to their
    // end, or as far as the car has driven while that is not known.
    final reports = [
      for (final w in c.reports.all)
        if (_concerns(w)) w,
    ];
    for (final w in reports.where((x) => x.kind == ReportKind.roadworks)) {
      final line = roadworksLine(w, r, driven: c.reports.driven(c.me));
      if (line.length < 2) continue;
      polylines.add(
        Polyline(
          points: line,
          strokeWidth: 6,
          color: warnAmber,
          borderStrokeWidth: 1.5, // seen on yellow and orange roads, too
          borderColor: ink,
          pattern: StrokePattern.dashed(segments: const [14, 10]),
        ),
      );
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
        // What a missing tile leaves free.
        backgroundColor: dark ? MapPalette.night.ground : const Color(0xFFE8EAED),
        minZoom: 3,
        onMapReady: onReady,
        onLongPress: (_, point) => c.setDestinationAt(point),
        onTap: (_, _) => onTap(),
        onPositionChanged: onMoved,
      ),
      children: [
        _tiles(dark),
        if (!c.navigating && c.routes.length > 1)
          OtherRoutesLayer(routes: c.routes, selected: c.selected, onChoose: c.selectRoute),
        PolylineLayer(polylines: polylines),
        SightsLayer(controller: c),
        // Signs only while navigating or driving: nothing is computed otherwise.
        if (signDots && (c.navigating || c.free.active)) SignDotsLayer(signs: mapSigns(c)),
        MarkerLayer(
          markers: [
            for (final r in trafficMarks(c.traffic.ahead(c.along, withDismissed: true)))
              Marker(
                point: r.event.position,
                rotate: true, // signs stay upright on a turned map
                width: 48,
                height: 48,
                // The "!" and "i" drawn on the sign are not read on their own.
                child: Semantics(
                  button: true,
                  label: trafficSemantics(r.event),
                  excludeSemantics: true,
                  onTap: () => onTrafficTap(r),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTrafficTap(r),
                    child: Center(
                      child: TrafficSymbol(kind: r.event.accident ? TrafficKind.accident : r.event.kind, size: 44),
                    ),
                  ),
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
          ],
        ),
        ParkingLayer(finder: c.plan.parking),
        if (c.parkWays.on) ParkingSignsLayer(controller: c, dark: dark),
        CarLayer(glide: glide, me: me, heading: c.heading, navigating: c.navigating),
      ],
    );
  }
}
