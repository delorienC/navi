/// Texts of the camera test. Nothing of it is spoken.
class CameraTexts {
  static const title = 'Kamera-Test';
  static const note =
      'Nur ein Test, braucht mehr Akku. Die Bilder bleiben auf dem Handy, '
      'Navi speichert und sendet sie nicht. Ändert nie dein Limit.';
  static const semantics =
      'Kamera-Test. Die Kamera sucht Tempolimit-Schilder. Nur ein Test, dein Limit ändert sich nie.';
  static const align = 'Kamera ausrichten';
  static const alignHint = 'Richte die Kamera auf die Schilder am rechten Straßenrand.';
  static const runs = 'Kamera-Test läuft';
  static String saw(int kmh) => 'Kamera sah: $kmh';
  static String sawSemantics(int kmh) => 'Kamera-Test: $kmh erkannt. Dein Limit bleibt.';
  static const failed = 'Kamera-Test: kein Bild von der Kamera';
  static const waiting = 'Warte auf das Kamerabild …';
  static const previewSemantics = 'Vorschaubild der Kamera';
  static const onlyStanding = 'Geht nur im Stand.';
  static const denied =
      'Ohne Kamerazugriff läuft der Kamera-Test nicht. Erlaube ihn in den Einstellungen deines Handys.';
}
