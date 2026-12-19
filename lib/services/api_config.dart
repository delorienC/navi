/// Zentrale Konfiguration der genutzten freien Dienste.
///
/// Alle Dienste basieren auf OpenStreetMap und sind für privaten Gebrauch mit
/// wenigen Anfragen kostenlos. Für mehr Last eigene Server eintragen.
class ApiConfig {
  static const userAgent = 'NaviPrivatApp/1.0 (private, non-commercial)';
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
}
