import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/trip_item.dart';
import '../logic/trip_line.dart';
import '../logic/trip_moves.dart';
import '../services/api_config.dart';
import '../services/map_tiles.dart';
import '../texts_review.dart';
import 'osm_attribution.dart';
import 'palette.dart';
import 'review_picture.dart';
import 'review_way.dart';

/// Shows where a question is about: the sign on a small map that is turned as the car
/// drove, with the way it took. An older entry without that way has an arrow where the car
/// came from. It cannot be moved.
class ReviewPreview extends StatelessWidget {
  final TripItem item;

  /// The name of the road, null while unknown.
  final String? street;
  final DateTime now;

  const ReviewPreview(this.item, {super.key, required this.now, this.street});

  static const zoom = 17.0;

  /// The arrow stands so far (m) before the sign; the middle of the map is between them.
  static const before = 45.0;

  @override
  Widget build(BuildContext context) {
    final bearing = item.entry.bearing, time = tripTime(item, now: now);
    LatLng back(double metres) => bearing == null ? item.at : pointAhead(item.at, bearing, -metres);
    final way = wayLayers(item);
    return Semantics(
      label: [
        bearing == null
            ? ReviewTexts.mapPlaceSemantics(time, street)
            : ReviewTexts.mapSemantics(towards(bearing), time, street),
        if (way.isNotEmpty) ReviewTexts.wayNote,
      ].join(' '),
      container: true,
      child: Stack(
        children: [
          ExcludeSemantics(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: back(before / 2),
                initialZoom: zoom,
                initialRotation: bearing == null ? 0 : -bearing,
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate: ApiConfig.tileUrl,
                  userAgentPackageName: ApiConfig.packageName,
                  maxNativeZoom: 19,
                  tileProvider: MapTiles.shared.provider,
                  reset: MapTiles.shared.reset,
                ),
                ...way,
                MarkerLayer(
                  rotate: true, // upright, however the map is turned
                  markers: [
                    if (bearing != null && item.entry.way.length < 2)
                      Marker(
                        key: const ValueKey('came-from'),
                        point: back(before),
                        width: 44,
                        height: 44,
                        child: const _Arrow(),
                      ),
                    Marker(
                      key: const ValueKey('asked-sign'),
                      point: item.at,
                      width: 56,
                      height: 56,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: routeBlue, width: 4),
                        ),
                        child: Center(child: ReviewPicture(item.what, size: 48)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Positioned(right: 0, bottom: 0, child: OsmAttribution()),
        ],
      ),
    );
  }
}

/// The driving direction, up as the map is turned to it.
class _Arrow extends StatelessWidget {
  const _Arrow();

  @override
  Widget build(BuildContext context) => const Stack(
    alignment: Alignment.center,
    children: [
      Icon(Icons.navigation, size: 44, color: Colors.white),
      Icon(Icons.navigation, size: 38, color: routeBlue),
    ],
  );
}
