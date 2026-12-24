/// Texts of the test announcement (Diana). "positiv" and "negativ" are
/// Dimitrios' words.
class TestCallTexts {
  static const cardTitle = 'Testansage';
  static const cardSay = 'Testansage';
  static const cardAlso = ['Testfrage', 'Test', 'Hörst du mich', 'Testdurchsage'];
  static const cardEffect =
      'Navi antwortet „Testansage positiv“. So weißt du, dass Navi dich hört und spricht. Geht auch während der Fahrt. Es wird nichts gespeichert.';

  static const button = 'Testansage starten';
  static const buttonSemantics = 'Testansage starten. Navi hört 8 Sekunden zu. Dann sag „Testansage“.';

  /// Shown only, never spoken (the recogniser would hear it).
  static const waiting = 'Sag jetzt: Testansage';
  static const waitingSemantics = 'Navi wartet auf das Wort Testansage.';

  static const positive = 'Testansage positiv';
  static const negative = 'Testansage negativ';
  static const negativeTip =
      'Navi hat dich nicht gehört. Leg das Handy weich hin, damit nichts brummt, und halte das Mikrofon frei.';
  static const negativeTipSemantics = 'Testansage negativ. $negativeTip';
}
