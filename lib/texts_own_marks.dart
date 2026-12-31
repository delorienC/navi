/// Texts of the own speed limits on the map.
class OwnMarkTexts {
  static String semantics(int kmh) => 'Dein Limit $kmh. Von dir eingetragen.';
  static const liftedSemantics = 'Dein Limit aufgehoben. Von dir eingetragen.';
  static const legendTimed =
      'Weiße Tafel unter dem Schild am Tacho: Das Limit gilt nur in diesen Stunden, zum Beispiel von 6 bis 22 Uhr.';
  static const legendEnded = 'Graue Scheibe mit schrägen Strichen am Tacho: Dein Limit ist beendet.';

  // Signs of OpenStreetMap on the map
  static String providedLimitSemantics(int kmh) => 'Tempolimit $kmh, aus OpenStreetMap, ohne Gewähr.';
  static const providedLiftedSemantics = 'Ende des Tempolimits, aus OpenStreetMap, ohne Gewähr.';
  static String providedSemantics(String name) => '$name, aus OpenStreetMap, ohne Gewähr.';
}
