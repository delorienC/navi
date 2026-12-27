import 'package:latlong2/latlong.dart';

import '../services/geo_math.dart';
import '../services/offline/roads.dart';
import '../services/road_data/road_packs.dart';
import '../services/way_cells.dart';
import '../services/way_store.dart';
import 'side_roads.dart';

/// Gathers the roads around [centre] for [SideRoads]: from the road files
/// [paths] on the phone and from [saved] roads. All within [near] metres,
/// farther away, up to [far], only those that lead on for long.
RoadSet sideRoadRegion(
  LatLng centre, {
  required List<String> paths,
  required List<RawWay> saved,
  required double near,
  required double far,
}) {
  final set = RoadSet();
  final packs = RoadPacks.open(paths);
  if (packs != null) {
    try {
      for (final key in WayCells.around(centre, far)) {
        final file = packs.packFor(key), bytes = file?.raw(key);
        if (file == null || bytes == null) continue;
        final (s, w, n, e) = WayCells.bounds(key);
        final close = distanceMeters(centre, LatLng((s + n) / 2, (w + e) / 2)) <= near;
        set.add(file, bytes, (k) => close ? SideRoads.passable(k) : k.index <= RoadKind.unclassified.index);
      }
    } finally {
      packs.close();
    }
  }
  set.addRaw(saved, SideRoads.passable);
  return set;
}
