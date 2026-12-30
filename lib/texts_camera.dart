/// Texts of the camera test. Nothing of it is spoken.
class CameraTexts {
  static const title = 'Kamera-Test';
  static const note =
      'Nur ein Test, braucht mehr Akku. Die Bilder bleiben auf dem Handy, '
      'Navi speichert und sendet sie nicht. Ändert nie dein Limit.';
  static const semantics =
      'Kamera-Test. Die Kamera sucht Tempolimit-Schilder. Nur ein Test, dein Limit ändert sich nie.';
  static const align = 'Kamera ausrichten';
  static const alignHint =
      'Der rechte Straßenrand soll im Bild sein, ungefähr reicht. '
      'Tippe weit vorn auf die Straße, dann wird sie scharf.';
  static const sharp = 'Scharfgestellt. Bleibt so für alle Fahrten.';
  static const notSharp = 'Nicht scharf geworden. Tippe noch einmal.';
  static const focusFree = 'Schärfe: automatisch';
  static const focusBySelf = 'Automatisch scharfstellen';
  static const runs = 'Kamera-Test läuft';
  static const reading = 'Kamera prüft ein Schild …';
  static const readingSemantics = 'Kamera-Test: Ein Schild wird geprüft.';
  static String behind(int metres) => '$metres m hinter dir';
  static String saw(int kmh) => 'Kamera sah: $kmh';
  static String sawSemantics(int kmh, [int? metres]) =>
      'Kamera-Test: $kmh erkannt${metres == null ? '' : ', $metres Meter hinter dir'}. Dein Limit bleibt.';
  static const failed = 'Kamera-Test: kein Bild von der Kamera';
  static const waiting = 'Warte auf das Kamerabild …';
  static const previewSemantics = 'Vorschaubild der Kamera. Doppeltippen stellt in der Mitte scharf.';
  static const onlyStanding = 'Geht nur im Stand.';
  static const denied =
      'Ohne Kamerazugriff läuft der Kamera-Test nicht. Erlaube ihn in den Einstellungen deines Handys.';
}
