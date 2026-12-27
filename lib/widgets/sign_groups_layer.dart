import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../services/geo_math.dart';
import 'palette.dart';

/// One sign for the map. [kind] tells equal ones, of which a place shows one;
/// [rank] is its turn in the group (0 first).
class MapSign {
  final LatLng at;
  final Object kind;
  final int rank;
  final bool provided;

  /// Taller than a cell: hours stand below it.
  final bool tall;
  final String label;
  final Widget child;

  const MapSign({
    required this.at,
    required this.kind,
    required this.rank,
    required this.label,
    required this.child,
    this.provided = false,
    this.tall = false,
  });
}

/// All signs on the map in one layer, so that none covers another: what is
/// close together on the screen stands in one group beside the road, with a
/// dot on the exact place.
class SignGroupsLayer extends StatelessWidget {
  /// Closer than this on the screen (dp) signs are one group.
  static const together = 48.0;

  /// From the place to the left edge of the group (dp).
  static const aside = 20.0;
  static const cell = 32.0, tallCell = 50.0, gap = 3.0, dot = 6.0;
  static const columns = 2, maxCells = 6;

  /// Below this zoom the provided signs are not shown.
  static const providedFromZoom = 15.0;

  /// The own signs first, the newest first, then the provided ones.
  final List<MapSign> signs;

  /// The nearer group lies on top.
  final LatLng? car;

  const SignGroupsLayer({super.key, required this.signs, this.car});

  /// The groups on the screen, each in the order in which it is shown.
  static List<List<MapSign>> groups(List<MapSign> signs, MapCamera camera) {
    final out = <List<MapSign>>[], spots = <Offset>[];
    final view = (Offset.zero & camera.nonRotatedSize).inflate(together * 2);
    for (final s in signs) {
      if (s.provided && camera.zoom < providedFromZoom) continue;
      final p = camera.latLngToScreenOffset(s.at);
      if (!view.contains(p)) continue;
      final i = spots.indexWhere((q) => (q - p).distance < together);
      if (i < 0) {
        out.add([s]);
        spots.add(p);
      } else if (!out[i].any((o) => o.kind == s.kind)) {
        out[i].add(s);
      }
    }
    return out;
  }

  static List<MapSign> _inOrder(List<MapSign> group) {
    final order = [for (final (i, s) in group.indexed) (s.rank, i, s)]
      ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    return [for (final (_, _, s) in order) s];
  }

  @override
  Widget build(BuildContext context) {
    final found = groups(signs, MapCamera.of(context));
    final me = car;
    if (me != null) {
      double far(List<MapSign> g) => distanceMeters(g.first.at, me);
      found.sort((a, b) => far(b).compareTo(far(a)));
    }
    return MarkerLayer(markers: [for (final g in found) _marker(g.first.at, _inOrder(g))]);
  }

  static Marker _marker(LatLng at, List<MapSign> group) {
    final more = group.length > maxCells;
    final shown = more ? group.sublist(0, maxCells - 1) : group;
    final cells = [
      for (final s in shown)
        Semantics(
          container: true, // each sign is read on its own
          child: SizedBox(
            width: cell,
            height: s.tall ? tallCell : cell,
            child: s.tall ? s.child : Center(child: s.child),
          ),
        ),
      if (more) _More(group.sublist(maxCells - 1)),
    ];
    final rows = [
      for (var i = 0; i < cells.length; i += columns)
        cells.sublist(i, i + columns > cells.length ? cells.length : i + columns),
    ];
    var height = (rows.length - 1) * gap;
    for (var i = 0; i < shown.length + (more ? 1 : 0); i += columns) {
      height += shown.skip(i).take(columns).any((s) => s.tall) ? tallCell : cell;
    }
    final half = aside + (cells.length > 1 ? columns * cell + gap : cell) + gap;
    return Marker(
      point: at,
      width: 2 * half, // the place is the middle, so a turned map turns the group around it
      height: height,
      rotate: true,
      child: IgnorePointer(
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            const _Dot(),
            Positioned(
              left: half + aside,
              top: 0,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: gap,
                children: [
                  for (final r in rows) Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: gap, children: r),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The exact place of a group.
class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => Container(
    width: SignGroupsLayer.dot + 3,
    height: SignGroupsLayer.dot + 3,
    decoration: BoxDecoration(
      color: ink,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 1.5),
    ),
  );
}

/// "+3" for the signs that have no room; read out by their names.
class _More extends StatelessWidget {
  final List<MapSign> hidden;

  const _More(this.hidden);

  @override
  Widget build(BuildContext context) => Semantics(
    label: [for (final s in hidden) s.label].join(' '),
    excludeSemantics: true,
    child: Container(
      width: SignGroupsLayer.cell,
      height: SignGroupsLayer.cell,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      child: Text(
        '+${hidden.length}',
        textScaler: TextScaler.noScaling,
        style: const TextStyle(color: ink, fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
  );
}
