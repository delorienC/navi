/// Texts of the camera for signs. Nothing of it is spoken.
class CameraTexts {
  static const title = 'Schilder-Kamera';
  static const note =
      'Ein Versuch: Die Kamera trägt Schilder selbst ein, ändert damit auch dein Limit und kann sich irren. '
      'Als Zusatz liest sie Länge, Entfernung, Uhrzeit und „bei Nässe“. Andere Zusätze, z. B. „Mo–Fr“, liest sie '
      'nicht. Schilder nur für Lkw lässt sie weg. Braucht mehr Akku. '
      'Navi speichert Foto und Ausschnitt 7 Tage auf dem Handy, die Fahrbahn unscharf. Nichts wird gesendet.';

  /// The small picture of the sign on the check page.
  static const pictureSemantics = 'Kamerabild des Schilds';
  static const pictureOpens = '$pictureSemantics. Doppeltippen zeigt das ganze Foto.';

  /// The whole photo.
  static const photoSemantics = 'Ganzes Foto der Kamera. Die Fahrbahn ist unscharf.';
  static const photoNote = 'Die Fahrbahn ist absichtlich unscharf.';

  /// The photos for a computer.
  static const trainingTitle = 'Fotos für das Training bereitstellen';
  static const trainingNote =
      'Die Fotos bleiben auf dem Handy, können aber per Kabel oder Debug-Verbindung geholt werden. '
      'Darauf können Menschen und Kennzeichen zu sehen sein. Navi löscht sie beim Ausschalten oder nach 7 Tagen (war Navi zu, beim nächsten Start).';
  static const semantics =
      'Schilder-Kamera. Ein Versuch: Die Kamera trägt Schilder selbst ein, '
      'ändert auch dein Limit und kann sich irren.';

  /// What it put in on the drive: "Kamera: Tempo 70", with a button that takes it back.
  static String entered(String name) => 'Kamera: $name';
  static String enteredSemantics(String text) => text.startsWith(agreed('')) ? text : '$text eingetragen.';

  /// After the driver's answer, tapped or said.
  static String stays(String name) => 'Bleibt: $name';
  static String takenBack(String name) => 'Zurückgenommen: $name';
  static String agreed(String name) => 'Eingetragen: $name';
  static const refused = 'Nicht eingetragen';
  static String limit(int kmh) => 'Tempo $kmh';

  /// With what the plate below the sign says: "Tempo 80 für 2 km" and "Tempo 80 in 2 km".
  static String lasting(String name, String length) => '$name für $length';
  static String ahead(String name, String distance) => '$name in $distance';
  static const reject = 'Falsch';
  static const rejectSemantics = 'Falsch. Eintrag der Kamera zurücknehmen.';

  /// On the page of the voice commands.
  static const yesTitle = 'Kamera: ja';
  static const yesEffect =
      'Solange die Meldung der Kamera steht: Eine Frage wird eingetragen, ein Eintrag bleibt. Sag das Wort allein.';
  static const noTitle = 'Kamera: nein';
  static const noEffect =
      'Solange die Meldung der Kamera steht: Eine Frage wird nicht eingetragen, ein Eintrag wird zurückgenommen. '
      'Sag das Wort allein.';

  // The questions: "Ja" always puts the sign in. What is read aloud never ends on "Ja"
  // or "Nein": the microphone would take that for the answer.

  /// It may only be for those who turn off: "Tempo 60 für dich?". Not put in.
  static String unsure(String name) => '$name für dich?';
  static String unsureSemantics(String name) =>
      '$name gilt vielleicht nur zum Abbiegen oder für die Ausfahrt. Für dich eintragen?';

  /// A limit for wet roads only: "Bei Nässe 80. Eintragen?". Not put in.
  static String wet(String name) => 'Bei Nässe ${name.replaceFirst('Tempo ', '')}. Eintragen?';
  static String wetSemantics(String name) => '$name gilt nur bei Nässe. Eintragen?';

  /// A limit that was seen too shortly to be sure: "Tempo 30?". Not put in.
  static String glimpsed(String name) => '$name?';
  static String glimpsedSemantics(String name) => 'Die Kamera hat $name nur kurz gesehen. Eintragen?';
  static const refuse = 'Nein';
  static String refuseSemantics(String name) => '$name nicht eintragen';

  /// Reading takes so long that signs go by.
  static const slow = 'Kamera startet neu. Schilder können fehlen.';
  static const slowSemantics = 'Die Kamera ist zu langsam und startet neu. Schilder können fehlen.';
  static const accept = 'Ja';
  static String acceptSemantics(String name) => '$name eintragen';

  /// Saved roadworks the camera did not see any more; asked about after the drive.
  static const worksGone = 'Baustelle gelöscht';

  /// All signs are shown, to test the camera on a road that is known already.
  static const allTitle = 'Alle Schilder anzeigen';
  static const allNote = 'Zum Testen: Navi zeigt auf der Fahrt auch Schilder, die es schon kennt oder nicht einträgt.';
  static String known(String name) => 'Schon bekannt: $name';
  static String notEntered(String name) => 'Nicht eingetragen: $name';

  /// Read at the green camera sign: it saw what holds already.
  static String agrees(String name) => 'Die Kamera erkennt auch $name.';

  /// In the place of the words that were heard, on the page "Schilder prüfen".
  static const heard = 'Von der Kamera erkannt';
  static String heardAs(String name) => '$heard: $name';
  static const wrong = 'Falsch erkannt';
  static const wrongSemantics = 'Falsch erkannt. Du wählst das richtige Schild oder die richtige Zahl.';

  static const align = 'Kamera ausrichten';

  /// Where the arch is, above the picture: found by the phone, by the driver, or not.
  static const aimHeight = 'Höhe passt, die Seite folgt beim Fahren. Tippen stellt scharf.';
  static const aimDone = 'Kamera ist ausgerichtet. Tippen stellt scharf.';
  static const aimFailed = 'Geht nicht von selbst. Zieh den Strich ans Straßenende. Tippen stellt scharf.';
  static const aimByHand = 'Von Hand eingestellt. Gilt, solange das Handy so steht. Tippen stellt scharf.';
  static const aimBlind = 'Neigung nicht messbar. Zieh den Strich ans Straßenende. Tippen stellt scharf.';
  static const aimFlat = 'Handy liegt flach. Stell es aufrecht, mit der Kamera zur Straße.';

  /// The same in short, once on a drive.
  static const aimed = 'Kamera ist ausgerichtet';
  static const aimLater = 'Kamera im Stand ausrichten';

  /// Actions of a screen reader that move the handle by a step.
  static const moveLeft = 'Strich nach links';
  static const moveRight = 'Strich nach rechts';
  static const moveUp = 'Strich nach oben';
  static const moveDown = 'Strich nach unten';

  /// In the place of the hint when the end of the road is too close to an edge.
  static const offLeft = 'Zu weit links. Dreh das Handy etwas nach links.';
  static const offRight = 'Zu weit rechts. Dreh das Handy etwas nach rechts.';
  static const offHigh = 'Zu hoch oder zu tief. Neige das Handy, bis die Straße mittiger liegt.';

  /// In the place of the hint while the camera sees poorly.
  static const poorDark = 'Zu dunkel. Schilder können fehlen.';
  static const poorBlurred = 'Bild unscharf. Tippe zum Scharfstellen ins Bild.';
  static const poorSlow = 'Das Handy kommt nicht nach. Schilder können fehlen.';
  static const sharp = 'Scharfgestellt. Bleibt so für alle Fahrten.';
  static const notSharp = 'Nicht scharf geworden. Tippe noch einmal.';
  static const focusFree = 'Schärfe: auf die Ferne';
  static const aimBySelf = 'Wieder selbst ausrichten';

  /// What the sign of the camera says to a screen reader, one per state.
  static const runs = 'Schilder-Kamera läuft.';
  static const checking = 'Die Kamera prüft ein Schild.';
  static const unread = 'Schild gesehen, aber nicht gelesen.';
  static const poor = 'Die Kamera sieht schlecht. Schilder können fehlen.';

  /// The sign of the camera can be tapped.
  static String signSemantics(String state) => '$state $align.';
  static const alignLater = 'Ausrichten nur im Stand';
  static const reading = 'Kamera prüft ein Schild …';
  static const readingSemantics = 'Ausrichten: Ein Schild wird geprüft.';
  static String saw(String name) => 'Kamera sah: $name';
  static String sawSemantics(String name) => 'Ausrichten: $name erkannt. Nichts wird eingetragen.';
  static const failed = 'Schilder-Kamera: kein Bild';
  static const waiting = 'Warte auf das Kamerabild …';
  static const previewSemantics =
      'Vorschaubild der Kamera. Geprüft wird nur der Bogen links, oben und rechts. '
      'Der Strich gehört ans Ende der Straße, er lässt sich über die Aktionen verschieben. '
      'Doppeltippen stellt am Strich scharf.';
  static const onlyStanding = 'Geht nur im Stand.';
  static const denied =
      'Ohne Kamerazugriff läuft die Schilder-Kamera nicht. Erlaube ihn in den Einstellungen deines Handys.';
}
