import 'texts_guidance.dart';

/// Texts for signs and limits that hold only so far ("Tempo 80 für 2 Kilometer").
class LengthTexts {
  static const limitEnd = 'Tempolimit Ende';

  static String _km(int m) => (m / 1000).toStringAsFixed(1).replaceAll('.', ',').replaceAll(',0', '');

  /// "1,2 km" or "800 m".
  static String shown(int m) => m >= 1000 ? GuidanceTexts.km(_km(m)) : GuidanceTexts.metres(m);

  /// "1,2 Kilometer" or "800 Meter".
  static String spoken(int m) => m >= 1000 ? '${_km(m)} Kilometer' : '$m Meter';

  // Confirmations.
  static String banner(String name, int m) => 'Verstanden: $name, ${shown(m)}';
  static String limitName(int kmh, [String? hours]) => hours == null ? 'Tempo $kmh' : 'Tempo $kmh, $hours Uhr';
  static const badBanner = 'Länge nur 50 Meter bis 20 Kilometer';

  // The rest in the list, counting down.
  static String restShown(int m) => 'noch ${shown(m)}';
  static String restSemantics(String name, int m) => '$name, noch ${spoken(m)}';
  static String limitRestSemantics(int kmh, int m) => 'Limit $kmh gilt noch ${spoken(m)}';

  // Page "Sprachbefehle".
  static const signTitle = 'Schild mit Länge';
  static const signSay = 'Wildwechsel 1,2 Kilometer';
  static const signAlso = ['Wildwechsel für 1,2 Kilometer', 'Schild Wild 1,2 Kilometer'];
  static const signEffect =
      'Manche Schilder gelten nur ein Stück. Sag die Länge dazu, auch in Metern. Navi zeigt, wie viel noch bleibt, und zählt herunter. '
      'Bei Stopp, Vorfahrt achten und Ampel heißt die Zahl: so weit voraus.';
  static const limitTitle = 'Tempolimit mit Länge';
  static const limitSay = 'Tempo 80 für 2 Kilometer';
  static const limitAlso = ['Tempo 80 auf 2 Kilometer', 'Tempo 80, 2 Kilometer'];
  static const limitEffect =
      'Das Limit gilt nur so weit, auch in Metern. Navi zeigt, wie viel noch bleibt. Danach endet es still.';
  static const shortTitle = 'Tempolimit für ein kurzes Stück';
  static const shortSay = 'Tempo 30 für 50 Meter';
  static const shortAlso = ['Tempo 30 auf 50 Meter', 'Tempo 30, 50 Meter'];
}
