import 'dart:typed_data';

import 'package:latlong2/latlong.dart';

import 'point_file.dart';

/// Places where cars and motorbikes often had accidents with injured people,
/// from a file in the app made by tool/build_accidents.py out of the
/// Unfallatlas. Never made from speed cameras.
class AccidentSpots {
  static AccidentSpots instance = AccidentSpots();

  /// Accidents this far around the place belong to it (m).
  static const radius = 50.0;

  /// About a kilometre: farther than any warning reaches (degrees).
  static const _reach = 0.01;

  final PointFile _file;

  AccidentSpots({Future<ByteData> Function()? open})
    : _file = PointFile('assets/roads/accidents.bin', const {'NAVIACC1'}, open: open);

  /// Reads the file once; without it there are no places.
  Future<void> load() => _file.load();

  /// The places around [me], up to at least 500 m away.
  List<LatLng> near(LatLng me) => [
    for (final p in _file.around(
      south: me.latitude - _reach,
      west: me.longitude - _reach,
      north: me.latitude + _reach,
      east: me.longitude + _reach,
    ))
      p.at,
  ];
}
