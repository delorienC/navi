import '../texts_screen.dart';

/// Zentrale Konfiguration der genutzten freien Dienste.
///
/// Alle Dienste basieren auf OpenStreetMap und sind für privaten Gebrauch mit
/// wenigen Anfragen kostenlos. Für mehr Last eigene Server eintragen.
class ApiConfig {
  static const userAgent = 'Navi/1.0 (+https://github.com/delorienC/navi)';
  static const packageName = 'io.github.delorienc.navi';

  /// Kartenkacheln (OpenStreetMap Standard).
  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Routing (OSRM von FOSSGIS, mit Auto-, Rad- und Fußprofil).
  static const routingBase = 'https://routing.openstreetmap.de';

  /// Ersatz-Router, falls FOSSGIS nicht antwortet (nur Auto).
  static const routingFallback = 'https://router.project-osrm.org';

  /// Suche mit Vorschlägen beim Tippen.
  static const photonBase = 'https://photon.komoot.io';

  /// Ersatz-Suche.
  static const nominatimBase = 'https://nominatim.openstreetmap.org';

  /// Overpass instances for speed limits, tried in this order. The main
  /// instance is meant for the OSM community only, so it is the last resort.
  static const overpassEndpoints = [
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass.kumi.systems/api/interpreter',
  ];

  /// OpenStreetMap API, only used to send a note the driver chose to send.
  static const osmApiBase = 'https://api.openstreetmap.org';

  /// Page of a note on openstreetmap.org.
  static String osmNoteUrl(int id) => 'https://www.openstreetmap.org/note/$id';

  /// Where the road files of the states lie (index.json and *.roads). Empty:
  /// loading them is off. For tries: --dart-define=ROAD_DATA_BASE=http://…
  static const roadDataBase = String.fromEnvironment('ROAD_DATA_BASE');

  /// Note to show wherever a speed limit from OpenStreetMap is displayed.
  static const speedLimitNotice =
      ScreenTexts.limitSource;
}
