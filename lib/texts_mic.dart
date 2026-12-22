/// Texts of the microphone mode (Diana). Spoken texts have no extra
/// punctuation so the voice reads them fluently.
class MicTexts {
  /// Read by a screen reader when the own limit ends by itself (Diana).
  static const limitEnded = 'Limit beendet';
  static const switchTitle = 'Mikrofon';
  static const switchNote =
      'Navi hört zu. Sag zum Beispiel „Tempolimit 50“. Die Knöpfe zeigen nur, was du sagen kannst.';
  static String switchSemantics(bool on) =>
      'Mikrofon, ${on ? 'an' : 'aus'}. Navi hört auf Sprachbefehle.';
  static const onAnnouncement = 'Mikrofon an, ich höre zu';
  static const offAnnouncement = 'Mikrofon aus';

  static const hintLimit = 'Sag: Tempolimit 50';
  /// Landscape: the button is only about 96 dp wide.
  static const hintLimitShort = 'Sag: Limit 50';
  static const hintRoadworks = 'Sag: Baustelle 70';
  static const hintClosure = 'Sag: Sperre';
  static const hintJam = 'Sag: Stau';
  static String buttonSemantics(String name, String hint) => '$name. Nur zum Sagen: $hint';

  static const rejectedLimit = 'Tempo nicht möglich';
  /// A command word was heard but not the number (spoken and banner).
  static String heardBack(String what, int meters) => 'Eingetragen: $what, $meters Meter weiter hinten';
  static String savedBack(String what, int meters) => '$what, $meters Meter weiter hinten';
  static const numberNotHeardSpoken = 'Die Zahl habe ich nicht verstanden';
  static const numberNotHeardBanner = 'Zahl nicht verstanden';
  static const nothingToUndo = 'Nichts zum Zurücknehmen';
  static const undone = 'Zurückgenommen';
  static String saved(String what) => '$what gespeichert';
  static String heardBanner(String what) => 'Verstanden: $what';
  static const heardUndo = 'Verstanden: zurück';

  static const permissionTitle = 'Mikrofon erlauben';
  // Diana's sentence 2 ("Navi speichert keine Aufnahmen") is true: the app
  // keeps nothing. Sentence 1 had to say who recognises the speech: with a
  // missing offline pack Android and iOS may use their online service.
  static const permissionBody =
      'Navi hört nur zu, solange das Mikrofon an ist. Dein Handy erkennt, was du sagst: '
      'wenn möglich auf dem Gerät, sonst über das Internet. Navi speichert keine Aufnahmen.';
  static const permissionYes = 'Erlauben';
  static const permissionNo = 'Nicht jetzt';
  static const deniedBanner = 'Ohne Erlaubnis geht kein Sprechen. Die Knöpfe bleiben zum Tippen.';
  static const unavailable = 'Spracherkennung ist auf diesem Handy nicht verfügbar.';
  static const failedBanner = 'Das Mikrofon hört nicht mehr zu. Die Knöpfe bleiben zum Tippen.';
  static const legend =
      'Mikrofon an: Die Knöpfe unten sind nur Hinweise. Sag den Befehl, zum Beispiel „Tempolimit 50“.';
}
