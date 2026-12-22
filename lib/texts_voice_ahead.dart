import 'services/format.dart';

/// Texts of "Baustelle voraus" and the corrections (Diana). Spoken texts hold
/// no command word, so the microphone never takes them for a command.
class AheadVoiceTexts {
  /// "2 km" for the board and the banner, "2 Kilometer" for speech.
  static String shortDistance(int meters) =>
      meters >= 1000 ? formatDistance(meters.toDouble()).replaceAll(',0 ', ' ') : '$meters m';
  static String spokenDistance(int meters) {
    if (meters < 1000) return '$meters Meter';
    final km = meters / 1000;
    final text = km == km.roundToDouble() ? '${km.round()}' : km.toStringAsFixed(1).replaceAll('.', ',');
    return km == 1 ? 'ein Kilometer' : '$text Kilometer';
  }

  // C: Baustelle 2 Kilometer voraus
  static String roadworksAheadBanner(int meters) => 'Verstanden: Baustelle in ${shortDistance(meters)}';
  static String roadworksAheadSpoken(int meters) => 'Eingetragen, ${spokenDistance(meters)} voraus';
  static String roadworksAheadNoRouteBanner(int meters) =>
      'Baustelle vorgemerkt, ${shortDistance(meters)} voraus. Ohne Route gilt sie, sobald du dort fährst.';
  static const roadworksAheadNoRouteSpoken = 'Vorgemerkt, gilt auf dieser Strecke';
  static String roadworksAheadSemantics(int meters) => 'Baustelle in ${spokenDistance(meters)} eingetragen.';

  /// Provisional: Diana's text said 5 km, the limit is 10 km (Dimitrios).
  static const roadworksAheadTooFar = 'So weit voraus geht es nicht. Bis 10 Kilometer.';
  static const roadworksAheadTooFarSpoken = 'Zu weit voraus';

  // E: corrections on the next pass
  static const roadworksGoneBanner = 'Verstanden: Baustelle entfernt';
  static const roadworksGoneSpoken = 'Vorgemerkte Baustelle entfernt';
  static const roadworksGoneSemantics = 'Gemerkte Baustelle entfernt.';
  static const roadworksNoneBanner = 'Hier ist keine Baustelle gemerkt';
  static const roadworksNoneSpoken = 'Keine Baustelle gemerkt';
  static String limitChangedBanner(int kmh) => 'Verstanden: $kmh, alte Werte hier entfernt';
  static String limitChangedSpoken(int kmh) => '$kmh gilt jetzt, alte Werte entfernt';
  static String limitChangedSemantics(int kmh) =>
      'Limit $kmh gilt jetzt. Alte gemerkte Werte an dieser Stelle sind entfernt.';
}
