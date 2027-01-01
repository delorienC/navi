/// Texts of the microphone mode. Spoken texts have no extra
/// punctuation so the voice reads them fluently.
class MicTexts {
  /// Read by a screen reader when the own limit ends by itself.
  static const limitEnded = 'Limit beendet';
  static const switchTitle = 'Mikrofon';
  static const switchNote =
      'Navi hört zu. Sag zum Beispiel „Tempolimit 50“. Die Knöpfe zeigen nur, was du sagen kannst.';
  static String switchSemantics(bool on) => 'Mikrofon, ${on ? 'an' : 'aus'}. Navi hört auf Sprachbefehle.';
  static const onAnnouncement = 'Mikrofon an, ich höre zu';
  static const offAnnouncement = 'Mikrofon aus';

  /// Landscape: the button is only about 96 dp wide.
  static const hintLimitShort = 'Sag: Limit 50';
  static const hintRoadworks = 'Sag: Baustelle 70';
  static const hintClosure = 'Sag: Sperre';
  static const hintJam = 'Sag: Stau';
  static String buttonSemantics(String name, String hint) => '$name. Nur zum Sagen: $hint';

  static const rejectedLimit = 'Tempo nicht möglich';

  /// A command word was heard but not the number.
  static String heardBack(String what, int meters) => 'Eingetragen: $what, $meters Meter weiter hinten';
  static const numberNotHeardBanner = 'Zahl nicht verstanden';
  static const nothingToUndo = 'Nichts zum Zurücknehmen';
  static String heardBanner(String what) => 'Verstanden: $what';

  /// Two banners of one sentence as one: "Verstanden: Tempolimit 70, Überholverbot".
  static String joined(String first, String next) => '$first, ${next.replaceFirst(heardBanner(''), '')}';
  static const heardUndo = 'Verstanden: zurück';

  static const tipSilent =
      'Navi bestätigt deine Eingaben nicht mit der Stimme. Was es verstanden hat, siehst du kurz auf dem Bildschirm.';
  static const tipSeveral =
      'Mehrere Schilder an einer Stelle sagst du ohne Pause hintereinander, zum Beispiel „Ortschaft Tempo 50 Spurrillen Überholverbot“.';

  static const bluetoothTitle = 'Über Bluetooth hören';
  static const bluetoothNote =
      'Navi hört über ein verbundenes Headset oder die Freisprechanlage statt über das Handy. '
      'Musik kann dann wie beim Telefonieren klingen oder verstummen, das Auto kann „Anruf“ zeigen.';
  static const bluetoothSemantics =
      'Über Bluetooth hören. Navi hört über ein verbundenes Headset oder die Freisprechanlage. '
      'Ausgeschaltet hört es über das Handy.';

  static const permissionTitle = 'Mikrofon erlauben';
  // The second sentence ("Navi speichert keine Aufnahmen") is true: the app
  // keeps nothing. Sentence 1 had to say who recognises the speech: with a
  // missing offline pack Android and iOS may use their online service.
  static const permissionBody =
      'Navi hört nur zu, solange das Mikrofon an ist. '
      'Ist ein Headset oder eine Freisprechanlage verbunden, kann Navi darüber hören, auch was andere in der Nähe sagen. '
      'Dein Handy erkennt, was du sagst: '
      'meist über das Internet beim Anbieter der Spracherkennung (Google oder Apple), '
      'ohne Netz auf dem Gerät. Navi speichert keine Aufnahmen.';
  static const permissionYes = 'Erlauben';
  static const permissionNo = 'Nicht jetzt';
  static const deniedBanner = 'Ohne Erlaubnis geht kein Sprechen. Die Knöpfe bleiben zum Tippen.';
  static const unavailable = 'Spracherkennung ist auf diesem Handy nicht verfügbar.';
  static const failedBanner = 'Das Mikrofon hört nicht mehr zu. Die Knöpfe bleiben zum Tippen.';

  // The microphone is on but hears nothing
  static const deafNoNetwork = 'Mikrofon hört nichts. Kein Netz, kein deutsches Sprachpaket auf dem Handy.';
  static const deafNoNetworkSemantics =
      'Das Mikrofon hört nichts. Kein Netz und kein deutsches Sprachpaket auf dem Handy. Siehe Hilfe unter Sprachbefehle.';
  static const deafNoAnswer = 'Mikrofon hört nichts. Die Spracherkennung antwortet nicht.';
  static const deafNoAnswerSemantics =
      'Das Mikrofon hört nichts. Die Spracherkennung des Handys antwortet nicht. Navi versucht es weiter.';
  static const deafState = 'Mikrofon an, hört nichts';
  static const tipOffline =
      'Ohne Netz hört Navi dich nur mit dem deutschen Sprachpaket. Lade es vorher selbst im WLAN herunter, in den Einstellungen deines Handys bei der Spracherkennung.';

  static const legend =
      'Mikrofon an: Die Knöpfe unten sind nur Hinweise. Sag den Befehl, zum Beispiel „Tempolimit 50“.';
}
