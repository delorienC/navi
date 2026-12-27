/// Texts for dead spots, the saved return route, the search without network
/// and leaving the route. Spoken texts hold no command word.
class OfflineTexts {
  // New destination without network: Navi keeps trying by itself.
  static const noNetNewDestinationSpoken = 'Kein Netz, ich versuche es weiter';
  static const routeArrivedSpoken = 'Route steht';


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
  static const reroutedSpoken = 'Neue Route steht';
  /// Instead of "Wenden" in the first 2 km after turning off.
  static const keepGoing = 'Fahr einfach weiter';
  static const noReroute = 'Keine neue Route. Fahr einfach weiter.';


  // Strips
  static const freeTitle = 'Freie Fahrt';
  static const freeDetail = 'ohne Ziel';
  static const noNetTitle = 'Kein Netz';
  static const noNetDetail = 'Route kommt von selbst, sobald wieder Netz da ist';
  static const noNetSemantics = 'Kein Netz. Die Route kommt von selbst, sobald wieder Netz da ist.';
  static const savedTitle = 'Gespeicherte Route';
  static const savedDetail = 'Ohne Netz. Wird ersetzt, sobald Netz da ist.';
  static const savedSemantics = 'Gespeicherte Route. Ohne Netz. Sie wird ersetzt, sobald Netz da ist.';
  static const reroutingSemantics = 'Neue Route wird berechnet';
}
