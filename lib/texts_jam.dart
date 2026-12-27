import 'texts_guidance.dart';

/// Texts of a jam on the route: its length, a detour round it and that it is
/// gone. The spoken ones never end on Stau, Sperre, Baustelle or a
/// number, else the microphone would take them for a command.
class JamTexts {
  static String _km(double metres) {
    final km = metres / 1000;
    return km < 10
        ? (km < 0.1 ? 0.1 : km).toStringAsFixed(1).replaceAll('.', ',').replaceAll(RegExp(r',0$'), '')
        : '${km.round()}';
  }

  static String _min(int minutes) => minutes == 1 ? 'eine Minute' : '$minutes Minuten';

  /// "1 Kilometer", "3,5 Kilometer"; [dative]: "3,5 Kilometern".
  static String _spokenKm(double metres, {bool dative = true}) {
    final km = _km(metres);
    if (km == '1') return dative ? GuidanceTexts.oneKilometreSpoken : 'einen Kilometer';
    return '$km Kilometer${dative ? 'n' : ''}';
  }

  static String title(double length) => 'Stau, ${_km(length)}\u00a0km lang';
  static String detail(String road, double ahead, int? minutes) =>
      ['$road, ${_km(ahead)}\u00a0km voraus', if (minutes != null) '+$minutes\u00a0min'].join(' · ');
  static String detailInside(String road, double left) => '$road, jetzt · noch ${_km(left)}\u00a0km';
  static String capsule(double ahead, int? minutes, {bool large = false}) =>
      ['${_km(ahead)}\u00a0km', if (minutes != null && !large) '+$minutes\u00a0min'].join(' · ');
  static String sheet(double length, int? minutes) =>
      ['${_km(length)}\u00a0km lang', if (minutes != null) '+$minutes\u00a0min'].join(' · ');
  static String speak(String road, double ahead, double length, int? minutes) =>
      'In ${_spokenKm(ahead)} ist auf der $road ein Stau von ${_spokenKm(length)} Länge'
      '${minutes == null ? '' : ', das kostet etwa ${_min(minutes)} extra'}.';

  static String oldTitle(String clock) => 'Stau, Stand $clock';
  static String oldSemantics(String road, double length, double ahead, String clock) =>
      'Stau auf der $road, ${_spokenKm(length, dative: false)} lang, in ${_spokenKm(ahead)}. '
      'Stand $clock Uhr, keine Verbindung.';

  static const goneTitle = 'Stau aufgelöst';
  static String goneDetail(String road) => '$road · Route bleibt';
  static const goneSpoken = 'Der Stau besteht nicht mehr, wir können ohne Umleitung durchfahren.';

  static const freeTitle = 'Kein Stau hier';
  static const freeDetail = 'Meldung entfernt';
  static const freeSpoken = 'Hier fließt der Verkehr, ich nehme die Staumeldung weg.';

  static String detourTitle(int minutes) => 'Umleitung: $minutes\u00a0min schneller';
  static String detourDetail(String road) => 'Stau auf der $road umfahren';
  static String detourSpoken(int minutes) => 'Ich leite dich um den Stau herum, das spart ${_min(minutes)} Fahrzeit.';

  static const staysTitle = 'Route bleibt';
  static const staysDetail = 'Keine schnellere Umleitung';
  static const staysSpoken = 'Es gibt keine schnellere Umleitung, wir bleiben auf unserer Strecke.';

  static String warning(String? cause) => cause == null ? 'Verkehrswarnung' : 'Warnung: $cause';
  static const legendWarning = 'Warnung der Autobahn GmbH';
}
