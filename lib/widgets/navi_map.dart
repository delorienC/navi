import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../services/api_config.dart';
import '../traffic_models.dart';
import 'palette.dart';
import 'traffic_symbols.dart';
import 'user_marker.dart';

const _altGrey = Color(0xFF9AA0A6);

/// Greys the map tiles a little and lightens them, so the motorways are no
/// longer red and the route and the reports stand out. Saturation 0.4, then
/// 20 % white. Only the tiles are filtered, lines and symbols lie above.
const paleMapMatrix = <double>[
  0.4221, 0.3433, 0.0346, 0, 51, //
  0.1021, 0.6633, 0.0346, 0, 51, //
  0.1021, 0.3433, 0.3546, 0, 51, //
  0, 0, 0, 1, 0,
];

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

  const NaviMap({
    super.key,
    required this.controller,
    required this.mapController,
    required this.onReady,
    required this.onMoved,
    required this.onTap,
    required this.onTrafficTap,
  });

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
    if (r != null) {
      polylines.add(Polyline(
        points: r.points,
        strokeWidth: 8,
        color: routeBlue,
        borderStrokeWidth: 2.5,
        borderColor: const Color(0xFF0D47A1),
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
        minZoom: 3,
        onMapReady: onReady,
        onLongPress: (_, point) => c.setDestinationAt(point),
        onTap: (_, _) => onTap(),
        onPositionChanged: onMoved,
      ),
      children: [
        ColorFiltered(
          colorFilter: const ColorFilter.matrix(paleMapMatrix),
          child: TileLayer(
            urlTemplate: ApiConfig.tileUrl,
            userAgentPackageName: ApiConfig.packageName,
            maxNativeZoom: 19,
          ),
        ),
        PolylineLayer(polylines: polylines),
        MarkerLayer(markers: [
          for (final r in c.traffic.ahead(c.along, withDismissed: true).take(maxTrafficSymbols))
            Marker(
              point: r.event.position,
              width: 48,
              height: 48,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTrafficTap(r),
                child: Center(child: TrafficSymbol(kind: r.event.kind, size: 44)),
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
