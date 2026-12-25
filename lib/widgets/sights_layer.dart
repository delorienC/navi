import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../route_scenes.dart';
import 'palette.dart';

/// What the scenic route leads to, as small signs on the map (Susi): on the
/// drive only what still lies ahead, and only from [_near] on.
class SightsLayer extends StatelessWidget {
  final NaviController controller;
  const SightsLayer({super.key, required this.controller});

  static const _near = 13.0;

  /// The signs are chosen anew every so many metres, not all the time: they
  /// would come and go.
  static const _anew = 5000;

  static const _icons = {
    SightKind.view: Icons.landscape,
    SightKind.castle: Icons.castle,
    SightKind.town: Icons.location_city,
    SightKind.monument: Icons.account_balance,
  };

  /// [sights] without those that would lie on one before them on the screen.
  static List<SightOnWay> apart(List<SightOnWay> sights, Offset Function(LatLng) onScreen) {
    const least = 32.0;
    final out = <SightOnWay>[];
    for (final s in sights) {
      if (out.every((o) => (onScreen(o.at) - onScreen(s.at)).distance >= least)) out.add(s);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = controller, scenes = c.route?.scenes;
    if (scenes == null || (c.navigating && MapCamera.of(context).zoom < _near)) return const SizedBox.shrink();
    final from = c.navigating ? (c.along ~/ _anew * _anew).toDouble() : 0.0;
    return MarkerLayer(markers: [
      for (final s in apart([
        for (final s in scenes.forMap(from: from))
          if (!c.navigating || s.along > c.along) s
      ], MapCamera.of(context).latLngToScreenOffset))
          Marker(
            point: s.at,
            rotate: true,
            width: 28,
            height: 28,
            child: ExcludeSemantics(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                      color: Colors.white, shape: BoxShape.circle, border: Border.all(color: navGreen, width: 2)),
                  child: Icon(_icons[s.kind], size: 16, color: navGreen),
                ),
              ),
            ),
          ),
    ]);
  }
}
