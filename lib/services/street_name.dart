import 'package:latlong2/latlong.dart';

import 'geo_math.dart';
import 'road_data/road_library.dart';
import 'way_cells.dart';
import 'way_store.dart';

/// A road counts if it runs this close to the place (m).
const _onRoad = 25.0;

/// The name (or number) of the road at [at] from the road file on the phone;
/// null if there is none. Asks no server.
Future<String?> streetAt(LatLng at, {Future<RoadCells?> Function()? pack}) async {
  final file = await (pack ?? RoadLibrary.instance.cells)();
  final cell = file?.cell(WayCells.keyOf(at.latitude, at.longitude));
  if (cell == null) return null;
  String? best;
  var nearest = _onRoad;
  for (final w in cell.ways) {
    final name = w.name.isNotEmpty ? w.name : w.ref;
    if (name.isEmpty || w.points.length < 2) continue;
    final d = projectOnLine(at, w.points, cumulativeDistances(w.points)).offset;
    if (d <= nearest) (best, nearest) = (name, d);
  }
  return best;
}
