/// Texts for signs and limits that hold only so far ("Tempo 80 für 2 Kilometer").
class LengthTexts {
  static String _km(int m) => (m / 1000).toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');

  /// "1,2 km" or "800 m".
  static String shown(int m) => m >= 1000 ? '${_km(m)} km' : '$m m';

  /// "1,2 Kilometer" or "800 Meter".
  static String spoken(int m) => m >= 1000 ? '${_km(m)} Kilometer' : '$m Meter';

  // Confirmations: spoken never starts with a command word and ends on the unit.
  static String banner(String name, int m) => 'Verstanden: $name, ${shown(m)}';
  static String said(String name, int m) => '$name, ${spoken(m)}';
  static String limitName(int kmh, [String? hours]) => hours == null ? 'Tempo $kmh' : 'Tempo $kmh, $hours Uhr';
  static String limitSaid(int kmh, int m, [String? hours]) =>
      hours == null ? '$kmh gespeichert, ${spoken(m)}' : '$kmh von $hours Uhr, ${spoken(m)}';
  static const badSpoken = 'Länge geht nicht';
  static const badBanner = 'Länge nur 50 Meter bis 20 Kilometer';

  // The rest in the list, counting down.
  static String restShown(int m) => 'noch ${shown(m)}';
  static String restSemantics(String name, int m) => '$name, noch ${spoken(m)}';
  static String limitRestSemantics(int kmh, int m) => 'Limit $kmh gilt noch ${spoken(m)}';

  // Page "Sprachbefehle".
  static const signTitle = 'Schild mit Länge';
  static const signSay = 'Schild Wildwechsel 1,2 Kilometer';
  static const signAlso = ['Schild Wildwechsel 800 Meter', 'Schild Kurve 500 Meter'];
  static const signEffect =
      'Manche Schilder gelten nur ein Stück. Sag die Länge dazu. Navi zeigt unter dem Schild, wie viel noch bleibt, und zählt herunter.';
  static const limitTitle = 'Tempolimit mit Länge';
  static const limitSay = 'Tempo 80 für 2 Kilometer';
  static const limitAlso = ['Tempo 80 auf 2 Kilometer', 'Tempo 80, 2 Kilometer', 'Tempo 80 für 800 Meter'];
  static const limitEffect = 'Das Limit gilt nur so weit. Navi zeigt, wie viel noch bleibt, und beendet es von selbst.';
}
