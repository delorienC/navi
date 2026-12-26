/// Texts for dead spots, the saved return route, the search without network
/// and leaving the route (Diana). Spoken texts hold no command word.
class OfflineTexts {
  // New destination without network: Navi keeps trying by itself.
  static const noNetNewDestination = 'Kein Netz. Navi versucht es weiter.';
  static const noNetNewDestinationSpoken = 'Kein Netz, ich versuche es weiter';
  static const routeArrived = 'Route steht';
  static const routeArrivedSpoken = 'Route steht';

  // Saved return route
  static const savedRouteBadge = 'Gespeicherte Route';
  static const savedRouteBanner = 'Gespeicherte Route, ohne Netz';
  static const savedRouteSemantics = 'Gespeicherte Route. Navi hat sie vorher auf dem Handy abgelegt.';
  static const savedRouteReplaced = 'Neue Route geladen';

  // Search without network: saved places, towns and streets of the states loaded
  static const searchOfflineNote = 'Kein Netz. Navi sucht auf dem Handy.';
  static const searchOfflineEmpty = 'Kein Netz. Auf dem Handy nichts gefunden.';
  static const searchOfflineSemantics = 'Kein Netz. Navi sucht in gespeicherten Orten und geladenen Bundesländern.';
  static const searchNoHouses = 'Kein Netz, keine Hausnummern. Navi führt zur Straße.';
  static const searchNoHousesSemantics =
      'Kein Netz. Hausnummern kennt Navi jetzt nicht. Es führt etwa zur Mitte der Straße.';
  static const searchNoState = 'Kein Netz. Für die Suche fehlt das Bundesland.';
  static String streetIn(String place) => 'Straße in $place';
  static String near(String what, String place) => '$what bei $place';

  /// Name and place in one line, where there is room for one line only.
  static String oneLine(String name, String subtitle) =>
      subtitle.isEmpty ? name : '$name · ${subtitle.replaceFirst(streetIn(''), '')}';
  static const city = 'Stadt', village = 'Dorf', suburb = 'Ortsteil';

  // Coarse map in a dead zone
  static const mapCoarse = 'Karte ohne Netz, gröber';
  static const mapCoarseSemantics = 'Kein Netz. Die Karte ist gröber, die Route bleibt sichtbar.';

  // After turning off the route. Never "zurück" or "bitte wenden" in the first 2 km.
  static const rerouting = 'Neue Route wird berechnet';
  static const reroutingSpoken = 'Neue Route wird berechnet';
  static const reroutedBanner = 'Neue Route steht';
  static const reroutedSpoken = 'Neue Route steht';
  /// Instead of "Wenden" in the first 2 km after turning off (provisional until Diana's text).
  static const keepGoing = 'Fahr einfach weiter';
  static const noReroute = 'Keine neue Route. Fahr einfach weiter.';

  // Free drive without destination
  static const freeDriveBanner = 'Freie Fahrt: Navi zeigt Limits ohne Ziel';
  static const freeDriveSemantics = 'Freie Fahrt ohne Ziel. Navi zeigt trotzdem Limits und Warnungen.';

  // Strips
  static const freeTitle = 'Freie Fahrt';
  static const freeDetail = 'ohne Ziel';
  static const freeSemantics = 'Freie Fahrt, ohne Ziel';
  static const freeEndedSemantics = 'Freie Fahrt beendet';
  static const searchTooltipFree = 'Ziel suchen';
  static const endTooltipFree = 'Freie Fahrt beenden';
  static const noNetTitle = 'Kein Netz';
  static const noNetDetail = 'Route kommt von selbst, sobald wieder Netz da ist';
  static const noNetSemantics = 'Kein Netz. Die Route kommt von selbst, sobald wieder Netz da ist.';
  static const savedTitle = 'Gespeicherte Route';
  static const savedDetail = 'Ohne Netz. Wird ersetzt, sobald Netz da ist.';
  static const savedSemantics = 'Gespeicherte Route. Ohne Netz. Sie wird ersetzt, sobald Netz da ist.';
  static const reroutingTitle = 'Neue Route';
  static const reroutingDetail = 'wird berechnet';
  static const reroutingSemantics = 'Neue Route wird berechnet';
}
