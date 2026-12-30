import 'package:flutter/foundation.dart';

/// The free services the app uses, in one place.
///
/// All are built on OpenStreetMap and free for private use with few requests.
/// For more load enter servers of your own.
class ApiConfig {
  static const userAgent = 'Navi/1.0 (+https://github.com/delorienC/navi)';
  static const packageName = 'io.github.delorienc.navi';

  /// Map tiles (OpenStreetMap standard).
  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Routes (OSRM of FOSSGIS, with profiles for car, bicycle and foot).
  static const routingBase = 'https://routing.openstreetmap.de';

  /// In its place if FOSSGIS does not answer (car only).
  static const routingFallback = 'https://router.project-osrm.org';

  /// Search with suggestions while typing.
  static const photonBase = 'https://photon.komoot.io';

  /// In its place.
  static const nominatimBase = 'https://nominatim.openstreetmap.org';

  /// Overpass instances for speed limits, tried in this order. The main
  /// instance is meant for the OSM community only, so it is the last resort.
  static const overpassEndpoints = [
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  /// OpenStreetMap API, only used to send a note the driver chose to send.
  static const osmApiBase = 'https://api.openstreetmap.org';

  /// Where the road files of the states lie (index.json and *.roads). Empty:
  /// loading them is off. --dart-define=ROAD_DATA_BASE=https://…
  static final roadDataBase = safeBase(const String.fromEnvironment('ROAD_DATA_BASE'), release: kReleaseMode);

  /// [base], but in a release only with https: over http any device with the
  /// same address in a strange Wi-Fi could hand out wrong roads and limits.
  static String safeBase(String base, {required bool release}) =>
      !release || base.toLowerCase().startsWith('https://') ? base : '';
}
