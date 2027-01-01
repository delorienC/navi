/// Texts of forgetting what the driver and the camera have marked.
abstract final class ResetTexts {
  static const button = 'Gemerkte Schilder zurücksetzen';
  static const question = 'Gemerkte Schilder zurücksetzen?';
  static const about =
      'Gemerkte Tempolimits, Schilder, Ortsgrenzen und Baustellen werden gelöscht, von der Kamera und von dir. '
      'Offene Fragen zur Fahrt auch. Vorher sichert Navi alles auf dem Handy, nur die Fragen nicht. '
      'Favoriten, Strecken, Karten und Punkte bleiben.';
  static const cancel = 'Abbrechen';
  static const confirm = 'Zurücksetzen';
  static const done = 'Schilder zurückgesetzt. Die Sicherung liegt auf dem Handy.';
  static const failed = 'Zurücksetzen ging nicht. Nichts wurde gelöscht.';
  static String bringBack(DateTime at) =>
      'Sicherung vom ${at.day.toString().padLeft(2, '0')}.${at.month.toString().padLeft(2, '0')}.${at.year} zurückholen';
  static const broughtBack = 'Zurückgeholt. Die alten Einträge sind zu den jetzigen dazugekommen.';
  static const notBroughtBack = 'Zurückholen ging nicht. Die Sicherung bleibt.';
  static const onlyStanding = 'Geht nur im Stand und ohne laufende Fahrt.';
}
