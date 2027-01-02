import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'point_file.dart';

/// What stands at one place in OpenStreetMap.
enum OsmPointKind { light, zebra, railCrossing }

/// [bearing]: a light is only for cars that drive this way (degrees, in steps of 30);
/// null for all directions or if nobody knows.
typedef OsmPoint = ({OsmPointKind kind, LatLng at, double? bearing});

/// Traffic lights, zebra crossings and rail crossings of the whole country,
/// from a file in the app made by tool/build_points.py.
class OsmPoints {
  static OsmPoints instance = OsmPoints();

  final PointFile _file;

  OsmPoints({Future<ByteData> Function()? open})
    : _file = PointFile('assets/roads/points.bin', const {'NAVIPNT2', 'NAVIPNT1'}, open: open);

  bool get ready => _file.ready;

  /// Reads the file once; without it there are no places.
  Future<void> load() => _file.load();

  /// From this kind of the file on it is a light with a direction, see build_points.py.
  static const _directed = 3, _step = 30.0;

  /// The places in the squares that the box touches.
  List<OsmPoint> around({required double south, required double west, required double north, required double east}) => [
    for (final p in _file.around(south: south, west: west, north: north, east: east))
      p.kind < _directed
          ? (kind: OsmPointKind.values[p.kind], at: p.at, bearing: null)
          : (kind: OsmPointKind.light, at: p.at, bearing: (p.kind - _directed) * _step),
  ];
}
