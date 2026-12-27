/// Why something could not be done. Road data and route errors can reach the
/// screen.
class ErrorTexts {
  static const noRoutingServer = 'Keine Verbindung zum Routing-Server';
  static const routeFailed = 'Route konnte nicht berechnet werden';
  static const noRoute = 'Keine Route gefunden';
  static String routingStatus(int status) => 'Routing-Server antwortet mit $status';
  static String routing(Object message) => 'Routing-Fehler: $message';

  static const noRoadData = 'Keine Straßendaten';
  static const overpassSilent = 'Keine Antwort vom Overpass-Server';
  static const noOverpass = 'Keine Verbindung zum Overpass-Server';
  static const overpassBusy = 'Overpass: zu viele Anfragen';
  static String overpassStatus(int status) => 'Overpass antwortet mit $status';
  static const overpassUnreadable = 'Overpass-Antwort nicht lesbar';
  static const overpassUnfinished = 'Overpass-Abfrage nicht fertig geworden';

  static const noSuggestions = 'Suchvorschläge nicht verfügbar';
  static String searchFailed(int status) => 'Suche fehlgeschlagen ($status)';
}
