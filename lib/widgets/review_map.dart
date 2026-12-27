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

/// The entries on a map, the chosen one bigger with a blue ring. While moving,
/// [moving] is the place of the chosen sign: the finger drags the sign (shown
/// above the finger) or the map (the sign keeps its place on it).
class ReviewMap extends StatefulWidget {
  final List<TripItem> items;
  final TripItem? chosen;
  final LatLng? moving;
  final ValueChanged<LatLng> onMoving;
  final ValueChanged<TripItem> onTap;

  const ReviewMap({
    super.key,
    required this.items,
    required this.chosen,
    required this.moving,
    required this.onMoving,
    required this.onTap,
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
    final at = widget.moving ?? widget.chosen?.at;
    if (!_ready || at == null) return;
    if (old.moving == null && widget.moving != null) {
      _map.move(at, _map.camera.zoom);
    } else if (widget.moving == null && (old.chosen?.id != widget.chosen?.id || old.chosen?.at != at)) {
      _map.move(at, ReviewMap.zoom);
    } else if (widget.moving != null && !_map.camera.visibleBounds.contains(at)) {
      _map.move(at, _map.camera.zoom);
    }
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

  Marker _marker(TripItem i) {
    final chosen = i.id == widget.chosen?.id;
    final size = chosen ? 48.0 : 32.0;
    return Marker(
      key: ValueKey('mark-${i.id}'),
      point: i.at,
      width: size + 8,
      height: size + 8,
      child: GestureDetector(
        onTap: () => widget.onTap(i),
        child: Container(
          decoration: chosen
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: routeBlue, width: 4),
                )
              : null,
          child: Center(child: ReviewPicture(i.what, size: size)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final moving = widget.moving;
    final chosen = widget.chosen;
    final others = [
      for (final i in widget.items)
        if (i.id != chosen?.id) _marker(i),
    ];
    return Stack(
      key: _box,
      clipBehavior: Clip.hardEdge,
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: chosen?.at ?? const LatLng(51, 10),
            initialZoom: ReviewMap.zoom,
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onMapReady: () => _ready = true,
            onPositionChanged: (_, _) {
              if (widget.moving != null) setState(() {});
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
            MarkerLayer(markers: [...others, if (chosen != null && moving == null) _marker(chosen)]),
          ],
        ),
        if (moving != null && chosen != null && _ready) _handle(moving, chosen.what),
        const Positioned(right: 0, bottom: 0, child: OsmAttribution()),
      ],
    );
  }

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
