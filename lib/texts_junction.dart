import 'texts_ahead.dart';

/// Texts of the hint "Einmündung voraus" (Diana, specs/diana-spielemodus.md,
/// Nachtrag 2). The spoken ones hold no command word, are not teaching and
/// never end on a command word or a number.
class JunctionTexts {
  /// Title of the strip; the distance stands in its second line.
  static const title = 'Einmündung voraus';
  static const bannerDetail = 'Hier kann jemand herausfahren';

  static String banner(int m) => 'Einmündung in ${AheadTexts.meters(m)}';
  static String spoken(int m) => 'Achtung, Einmündung in ${AheadTexts.metersSpoken(m)}';
  static String semantics(int m) =>
      'Hinweis voraus. Einmündung in ${AheadTexts.meters(m)}. Hier kann jemand herausfahren, zum Beispiel aus einem Feldweg oder Hof.';
}
