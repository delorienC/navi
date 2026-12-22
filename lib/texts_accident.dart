/// Texts of the accident and its detour (Diana, specs/diana-voraus.md Teil C).
/// Spoken lines never end on Stau, Sperre, Baustelle or a number: the
/// microphone would take them for a command.
class AccidentTexts {
  static const titleAccident = 'Unfall voraus';
  static const titleJamAccident = 'Stau mit Unfall';

  static const speakSearching = 'Ich suche eine neue Route';
  static const speakFound = 'Neue Route gefunden, sie umgeht die Unfallstelle';
  static const speakNone = 'Keine bessere Route, die alte Route bleibt';
  static const speakOffline = 'Keine Verbindung, die alte Route bleibt';
  static const speakUndone = 'Alte Route wieder da';

  static const noticeFound = 'Unfall mit Stau voraus. Neue Route gefunden.';
  static const noticeNone = 'Unfall mit Stau voraus. Keine bessere Route, alte Route bleibt.';
  static const noticeOffline = 'Unfall mit Stau voraus. Keine Verbindung, alte Route bleibt.';
  static const noticeUndone = 'Alte Route wieder da';

  static const noticeUndoSemantics = 'Zurück zur alten Route';
  static const markSemantics = 'Unfall. Gefahrstelle auf deiner Route.';
  static const legendAccident = 'Weißes Dreieck mit rotem Rand: Unfall.';
}
