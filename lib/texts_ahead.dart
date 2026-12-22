/// Texts of the hint "ahead" (Diana). The spoken ones never contain the
/// words Tempolimit, Tempo or Limit and never end on a command word or a
/// number, so the recognition cannot take them for a voice command.
class AheadTexts {
  /// [m] is the real distance, rounded by the caller.
  static String meters(int m) => m == 1 ? '1 Meter' : '$m Meter';
  static String metersSpoken(int m) => m == 1 ? '1 Meter' : '$m Metern';

  static String speakLimit(int kmh, int m) => 'Höchstens $kmh in ${metersSpoken(m)}';
  static String speakLimitEnds(int m) => 'In ${metersSpoken(m)} wieder freie Fahrt';
  // "Baustelle in 800 Metern" is a voice command (roadworks ahead): Navi's own
  // hint says "voraus" first, so it is never taken for one.
  static String speakRoadworks(int m) => 'Baustelle voraus in ${metersSpoken(m)}';
  static String speakRoadworksLimit(int kmh, int m) =>
      'Baustelle voraus in ${metersSpoken(m)}, höchstens $kmh Stundenkilometer';
  static String speakClosure(int m) => 'Sperre in ${metersSpoken(m)}';
  static String speakJam(int m) => 'Stau in ${metersSpoken(m)}';

  static String showLimit(int kmh, int m) => 'Höchstens $kmh in ${meters(m)}';
  static String showLimitEnds(int m) => 'Freie Fahrt in ${meters(m)}';
  static String showRoadworks(int m) => 'Baustelle in ${meters(m)}';
  static String showRoadworksLimit(int kmh, int m) => 'Baustelle in ${meters(m)}, höchstens $kmh';
  static String showClosure(int m) => 'Sperre in ${meters(m)}';
  static String showJam(int m) => 'Stau in ${meters(m)}';

  // The strip in two lines: title bold, detail below.
  static String titleLimit(int kmh) => 'Höchstens $kmh';
  static const titleLimitEnds = 'Freie Fahrt';
  static String detail(int m) => 'in ${meters(m)}';

  static String semantics(String shown) => 'Hinweis voraus. $shown';

  static String ownMarkerSemantics(int kmh) => 'Dein Limit $kmh. Von dir eingetragen.';
  static const ownMarkerLiftedSemantics = 'Dein Limit aufgehoben. Von dir eingetragen.';
  static const ownMarkerNote = 'Von dir eingetragen';
}
