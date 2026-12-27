import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../route_scenes.dart';
import '../texts_scenic.dart';
import 'palette.dart';
import 'sight_list.dart';

/// What the scenic route leads to, as small signs on the map: on the
/// drive only what still lies ahead, and only from [_near] on.
class SightsLayer extends StatelessWidget {
  final NaviController controller;
  const SightsLayer({super.key, required this.controller});

  static const _near = 13.0;

  /// The signs are chosen anew every so many metres, not all the time: they
  /// would come and go.
  static const _anew = 5000;

  /// So many signs at most, and more when one looks closer.
  static const _few = 5, _many = 14, _closer = 11.0;

  /// What lies in the part of the map that is seen, the middle first.
  static List<SightOnWay> around(RouteScenes scenes, MapCamera camera) {
    final seen = [
      for (final s in scenes.toList)
        if (camera.visibleBounds.contains(s.at)) s,
    ];
    final far = {
      for (final s in seen) s: (camera.latLngToScreenOffset(s.at) - camera.nonRotatedSize.center(Offset.zero)).distance,
    };
    return (seen..sort((a, b) => far[a]!.compareTo(far[b]!))).take(_many).toList();
  }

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
    final camera = MapCamera.of(context);
    final from = c.navigating ? (c.along ~/ _anew * _anew).toDouble() : 0.0;
    final all = !c.navigating && camera.zoom >= _closer;
    return MarkerLayer(
      markers: [
        for (final s in apart([
          for (final s in all ? around(scenes, camera) : scenes.forMap(from: from, max: _few))
            if (!c.navigating || s.along > c.along) s,
        ], camera.latLngToScreenOffset))
          Marker(
            point: s.at,
            rotate: true,
            width: c.navigating ? 28 : 48,
            height: c.navigating ? 28 : 48,
            child: c.navigating
                ? ExcludeSemantics(child: IgnorePointer(child: _sign(s)))
                // Before the drive a tap tells what it is.
                : Semantics(
                    button: true,
                    label: ScenicTexts.name(s),
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => showSight(context, s),
                      child: Center(child: SizedBox.square(dimension: 28, child: _sign(s))),
                    ),
                  ),
          ),
      ],
    );
  }

  static Widget _sign(SightOnWay s) => Container(
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: navGreen, width: 2),
    ),
    child: Icon(sightIcons[s.kind], size: 16, color: navGreen),
  );
}
