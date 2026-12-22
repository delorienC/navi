import 'texts_ahead.dart';

/// Texts of "accident ahead" and of the detour around an accident jam (Diana).
/// The spoken ones never end on Stau, Sperre, Baustelle or a number.
class AccidentTexts {
  static const titleAccident = 'Unfall voraus';
  static const titleJamAccident = 'Stau mit Unfall';

  static String speakAccident(int m) => 'Achtung, Unfall in ${AheadTexts.metersSpoken(m)}';
  static String speakJamAccident(int m) => 'Achtung, Unfall mit Stau in ${AheadTexts.metersSpoken(m)}';
  static const speakSearching = 'Ich suche eine neue Route';
  static const speakFound = 'Neue Route gefunden, sie umgeht die Unfallstelle';
  static const speakNone = 'Keine bessere Route, die alte Route bleibt';
  static const speakOffline = 'Keine Verbindung, die alte Route bleibt';
  static const speakUndone = 'Alte Route wieder da';

  static const noticeFound = 'Unfall mit Stau voraus. Neue Route gefunden.';
  static const noticeNone = 'Unfall mit Stau voraus. Keine bessere Route, alte Route bleibt.';
  static const noticeOffline = 'Unfall mit Stau voraus. Keine Verbindung, alte Route bleibt.';
  static const noticeUndone = 'Alte Route wieder da';

  static String semanticsStrip(String title, int m) => 'Hinweis voraus. $title, in ${AheadTexts.meters(m)}.';
  static const noticeUndoSemantics = 'Zurück zur alten Route';
  static const markSemantics = 'Unfall. Gefahrstelle auf deiner Route.';
  static const legendAccident = 'Weißes Dreieck mit rotem Rand: Unfall.';
}
