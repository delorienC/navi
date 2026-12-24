import 'package:flutter_map/flutter_map.dart';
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

  static const _icons = {
    SightKind.view: Icons.landscape,
    SightKind.castle: Icons.castle,
    SightKind.town: Icons.location_city,
  };

  @override
  Widget build(BuildContext context) {
    final c = controller, scenes = c.route?.scenes;
    if (scenes == null || (c.navigating && MapCamera.of(context).zoom < _near)) return const SizedBox.shrink();
    return MarkerLayer(markers: [
      for (final s in scenes.forMap())
        if (!c.navigating || s.along > c.along)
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
