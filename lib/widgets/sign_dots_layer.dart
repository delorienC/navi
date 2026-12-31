import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../texts_sign_dots.dart';
import 'palette.dart';

/// One sign for the map: only its place is shown, its picture stands in the
/// list. [kind] tells equal ones, of which a dot names one.
class MapSign {
  final LatLng at;
  final Object kind;
  final bool provided;
  final String label;

  const MapSign({required this.at, required this.kind, required this.label, this.provided = false});
}

/// The places of all signs on the way as dots in the blue of the route. What
/// lies closer together than a dot is wide shares one.
class SignDotsLayer extends StatelessWidget {
  /// Width of a dot with its white ring and the dark line around it (dp).
  static const size = 18.0;

  /// Below this zoom the provided signs are not shown.
  static const providedFromZoom = 15.0;

  /// The own signs first, the newest first, then the provided ones.
  final List<MapSign> signs;

  const SignDotsLayer({super.key, required this.signs});

  /// What each dot on the screen stands for.
  static List<List<MapSign>> dots(List<MapSign> signs, MapCamera camera) {
    final out = <List<MapSign>>[], spots = <Offset>[];
    final view = (Offset.zero & camera.nonRotatedSize).inflate(size * 2);
    for (final s in signs) {
      if (s.provided && camera.zoom < providedFromZoom) continue;
      final p = camera.latLngToScreenOffset(s.at);
      if (!view.contains(p)) continue;
      final i = spots.indexWhere((q) => (q - p).distance < size);
      if (i < 0) {
        out.add([s]);
        spots.add(p);
      } else if (!out[i].any((o) => o.kind == s.kind)) {
        out[i].add(s);
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) => MarkerLayer(
    markers: [
      for (final d in dots(signs, MapCamera.of(context)))
        Marker(
          point: d.first.at,
          width: size,
          height: size,
          child: SignDot(label: SignDotTexts.semantics([for (final s in d) s.label])),
        ),
    ],
  );
}

/// A dot in the blue of the route, on light and dark maps alike.
class SignDot extends StatelessWidget {
  final String label;

  const SignDot({super.key, required this.label});

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: label,
    child: IgnorePointer(
      child: Container(
        width: SignDotsLayer.size,
        height: SignDotsLayer.size,
        padding: const EdgeInsets.all(1),
        decoration: const BoxDecoration(color: Color(0xFF0D47A1), shape: BoxShape.circle),
        child: Container(
          decoration: BoxDecoration(
            color: routeBlue,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
          ),
        ),
      ),
    ),
  );
}
