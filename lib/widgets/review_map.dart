import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/trip_review.dart';
import '../services/api_config.dart';
import '../services/map_tiles.dart';
import '../texts_review.dart';
import 'osm_attribution.dart';
import 'palette.dart';
import 'review_picture.dart';
import 'review_way.dart';

/// The map on which the sign [chosen] is moved to [moving]: the finger drags the sign
/// (shown above the finger) or the map (the sign keeps its place on it). It is turned as
/// the car drove. [others] are the signs around.
class ReviewMap extends StatefulWidget {
  final List<TripItem> others;
  final TripItem chosen;
  final LatLng moving;
  final ValueChanged<LatLng> onMoving;

  const ReviewMap({
    super.key,
    required this.others,
    required this.chosen,
    required this.moving,
    required this.onMoving,
  });

  static const zoom = 17.0;

  /// The sign stands this far above the exact place while moving (dp).
  static const lift = 56.0;
  static const handle = 64.0;
  static const _edge = 48.0;

  @override
  State<ReviewMap> createState() => _ReviewMapState();
}

class _ReviewMapState extends State<ReviewMap> {
  final _map = MapController();
  final _box = GlobalKey();
  bool _ready = false;

  @override
  void didUpdateWidget(ReviewMap old) {
    super.didUpdateWidget(old);
    if (_ready && !_map.camera.visibleBounds.contains(widget.moving)) _map.move(widget.moving, _map.camera.zoom);
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  /// The finger is at [global]: the exact place is there, the sign above it.
  void _drag(Offset global) {
    final box = _box.currentContext!.findRenderObject()! as RenderBox;
    final p = box.globalToLocal(global), size = box.size;
    var at = _map.camera.screenOffsetToLatLng(p);
    final push = Offset(
      p.dx < ReviewMap._edge ? -6 : (p.dx > size.width - ReviewMap._edge ? 6 : 0),
      p.dy < ReviewMap._edge ? -6 : (p.dy > size.height - ReviewMap._edge ? 6 : 0),
    );
    if (push != Offset.zero) {
      _map.move(_map.camera.screenOffsetToLatLng(size.center(Offset.zero) + push), _map.camera.zoom);
      at = _map.camera.screenOffsetToLatLng(p);
    }
    widget.onMoving(at);
  }

  Marker _marker(TripItem i) => Marker(
    key: ValueKey('mark-${i.id}'),
    point: i.at,
    width: 40,
    height: 40,
    child: Center(child: ReviewPicture(i.what, size: 32)),
  );

  @override
  Widget build(BuildContext context) => Stack(
    key: _box,
    clipBehavior: Clip.hardEdge,
    children: [
      FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: widget.moving,
          initialZoom: ReviewMap.zoom,
          initialRotation: -(widget.chosen.entry.bearing ?? 0),
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          onMapReady: () => setState(() => _ready = true),
          onPositionChanged: (_, _) {
            if (_ready) setState(() {});
          },
        ),
        children: [
          TileLayer(
            urlTemplate: ApiConfig.tileUrl,
            userAgentPackageName: ApiConfig.packageName,
            maxNativeZoom: 19,
            tileProvider: MapTiles.shared.provider,
            reset: MapTiles.shared.reset,
          ),
          ...wayLayers(widget.chosen),
          MarkerLayer(rotate: true, markers: [for (final i in widget.others) _marker(i)]),
        ],
      ),
      if (_ready) _handle(widget.moving, widget.chosen.what),
      const Positioned(right: 0, bottom: 0, child: OsmAttribution()),
    ],
  );

  Widget _handle(LatLng at, TripWhat what) {
    final p = _map.camera.latLngToScreenOffset(at);
    const width = ReviewMap.handle, lift = ReviewMap.lift;
    return Positioned(
      left: p.dx - width / 2,
      top: p.dy - lift - width / 2,
      width: width,
      height: lift + width / 2 + 6,
      child: Semantics(
        label: ReviewTexts.moveHandle,
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('move-handle'),
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (d) => _drag(d.globalPosition),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              Positioned(
                top: width / 2,
                child: Container(width: 2, height: lift, color: ink),
              ),
              Positioned(
                bottom: 0,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: routeBlue,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
              Positioned(top: (width - 48) / 2, child: ReviewPicture(what, size: 48)),
            ],
          ),
        ),
      ),
    );
  }
}
