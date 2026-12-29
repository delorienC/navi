import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'point_file.dart';

/// What stands at one place in OpenStreetMap.
enum OsmPointKind { light, zebra, railCrossing }

typedef OsmPoint = ({OsmPointKind kind, LatLng at});

/// Traffic lights, zebra crossings and rail crossings of the whole country,
/// from a file in the app made by tool/build_points.py.
class OsmPoints {
  static OsmPoints instance = OsmPoints();

  final PointFile _file;

  OsmPoints({Future<ByteData> Function()? open}) : _file = PointFile('assets/roads/points.bin', 'NAVIPNT1', open: open);

  bool get ready => _file.ready;

  /// Reads the file once; without it there are no places.
  Future<void> load() => _file.load();

  /// The places in the squares that the box touches.
  List<OsmPoint> around({required double south, required double west, required double north, required double east}) => [
    for (final p in _file.around(south: south, west: west, north: north, east: east))
      (kind: OsmPointKind.values[p.kind], at: p.at),
  ];
}
