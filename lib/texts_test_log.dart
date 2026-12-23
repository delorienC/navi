/// Texts of the test mode (Diana).
class TestLogTexts {
  static const menuTitle = 'Testmodus';
  static const offLine = 'Aus. Schreibt nichts mit.';
  static const onLine = 'Ein. Schreibt mit, was Navi hört, ohne Ton.';
  static String switchSemantics(bool on) =>
      'Testmodus, ${on ? 'an' : 'aus'}. Navi schreibt mit, was es hört und versteht.';

  /// Shown once after switching on.
  static const onBanner = 'Testmodus an. Schreibt mit, was Navi hört und versteht, samt Ort. '
      'Bleibt auf dem Handy, kein Ton. Auch Worte von Mitfahrern können im Protokoll landen.';
  static const offBanner = 'Testmodus aus';
  static const chip = 'TEST';
  static const chipSemantics = 'Testmodus an. Navi schreibt mit.';
  static const deleteTitle = 'Protokoll löschen';
  static const deleteConfirmTitle = 'Protokoll löschen?';
  static const deleteConfirmBody = 'Alle Einträge auf diesem Handy werden gelöscht.';
  static const deleteConfirmYes = 'Löschen';
  static const deleteConfirmNo = 'Abbrechen';
  static const deletedBanner = 'Protokoll gelöscht';
}
