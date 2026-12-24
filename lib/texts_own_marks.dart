/// Texts of the own speed limits on the map (Diana, specs/diana-voraus.md).
class OwnMarkTexts {
  static String semantics(int kmh) => 'Dein Limit $kmh. Von dir eingetragen.';
  static const liftedSemantics = 'Dein Limit aufgehoben. Von dir eingetragen.';
  static const legend =
      'Zahl im Schild mit blauem Rand: dein eigenes Limit. Es gilt vor der Karte und endet von selbst, wenn du abbiegst.';
  static const legendTimed =
      'Schild mit weißer Tafel darunter: Das Limit gilt nur in diesen Stunden, zum Beispiel von 6 bis 22 Uhr.';
  static const legendTimedOff =
      'Graues Schild mit Tafel: Das Limit gilt gerade nicht. Es ist gemerkt und gilt wieder in seinen Stunden.';
  static const legendEnded = 'Graue Scheibe mit schrägen Strichen: dein Limit ist beendet.';

  // Signs of OpenStreetMap on the map
  static const legendProvided =
      'Kleines Schild mit gestricheltem Rand: aus OpenStreetMap, ohne Gewähr. Deine Ansage ersetzt es, '
      'und das Schild an der Straße geht immer vor.';
  static String providedLimitSemantics(int kmh) => 'Tempolimit $kmh, aus OpenStreetMap, ohne Gewähr.';
  static const providedLiftedSemantics = 'Ende des Tempolimits, aus OpenStreetMap, ohne Gewähr.';
  static String providedSemantics(String name) => '$name, aus OpenStreetMap, ohne Gewähr.';
}
