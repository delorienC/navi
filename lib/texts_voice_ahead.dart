import 'services/format.dart';

/// Texts of "Baustelle voraus" and the corrections (Diana). Spoken texts hold
/// no command word, so the microphone never takes them for a command.
class AheadVoiceTexts {
  /// "2 km" for the board and the banner, "2 Kilometer" for speech.
  static String shortDistance(int meters) =>
      meters >= 1000 ? formatDistance(meters.toDouble()).replaceAll(',0 ', '\u00A0')
          .replaceAll(' ', '\u00A0') : '$meters\u00A0m';
  static String spokenDistance(int meters) {
    if (meters < 1000) return '$meters Meter';
    final km = meters / 1000;
    final text = km == km.roundToDouble() ? '${km.round()}' : km.toStringAsFixed(1).replaceAll('.', ',');
    return km == 1 ? 'ein Kilometer' : '$text Kilometer';
  }

  // C: Baustelle 2 Kilometer voraus
  static String roadworksAheadBanner(int meters) => 'Verstanden: Baustelle in ${shortDistance(meters)}';
  static String roadworksAheadNoRouteBanner(int meters) =>
      'Baustelle vorgemerkt, ${shortDistance(meters)} voraus. Ohne Route gilt sie, sobald du dort fährst.';
  static String roadworksAheadSemantics(int meters) => 'Baustelle in ${spokenDistance(meters)} eingetragen.';

  /// Provisional: Diana's text said 5 km, the limit is 10 km (Dimitrios).
  static const roadworksAheadTooFar = 'So weit voraus geht es nicht. Bis 10 Kilometer.';

  // E: corrections on the next pass
  static const roadworksGoneBanner = 'Alte Baustelle gelöscht';
  static const roadworksGoneSemantics = 'Alte gemerkte Baustelle gelöscht.';
  static const roadworksNoneBanner = 'Keine alte Baustelle hier. Eben Gesagtes: „Zurück“';
  static String limitChangedBanner(int kmh) => 'Verstanden: $kmh, alte Werte hier entfernt';
  static String limitChangedSemantics(int kmh) =>
      'Limit $kmh gilt jetzt. Alte gemerkte Werte an dieser Stelle sind entfernt.';

  // Ansagen im Voraus (Diana): "Tempo 70 in 300 Meter", "Ampel voraus"
  static String banner(String name, String dist) => 'Verstanden: $name, in $dist';
  static String bannerGuess(String name, String dist) => 'Verstanden: $name, ungefähr in $dist';
  static String pending(String name) => 'Vorgemerkt: $name. Gilt, sobald du dort fährst.';
  static String semantics(String name, String distSpoken) => '$name in $distSpoken eingetragen.';
  static String notUnderstoodBanner(String heard) => 'Nicht verstanden: „$heard“';
  static const notUnderstoodSemantics = 'Nicht verstanden. Der Eintrag liegt zur Prüfung bereit.';
  static String listDistance(String dist) => 'in $dist';
  static String listSemantics(String name, String distSpoken) => '$name in $distSpoken.';
  static const pageTitle = 'Im Voraus sagen';
  static const pageSay = 'Tempo 70 in 300 Meter';
  static const pageAlso = ['Ampel voraus', 'Stoppschild in 200 Metern', 'Baustelle in 1500 Meter'];
  static const pageEffect =
      'Navi trägt es weiter vorn auf deiner Strecke ein. Ein Limit gilt erst ab dem Schild. Sagst du keine Meter, nimmt Navi die nächste Kreuzung, sonst 100 Meter.';
  static const pageTip = 'Das geht bei allen Schildern und Limits. Du musst nicht warten, bis du am Schild bist.';
}
