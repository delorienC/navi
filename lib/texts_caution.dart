import 'texts_ahead.dart';

/// Texts of the hint to be especially careful. The spoken ones follow
/// the rules of [AheadTexts] for the microphone.
class CautionTexts {
  static const title = 'Besonders vorsichtig';
  static const reason = 'Viele Unfälle';
  static String detail(int m) => '$reason in ${AheadTexts.meters(m)}';
  static String capsule(int m) => 'Unfälle · $m m';
  static String semantics(int m) => 'Hinweis voraus. $title. ${detail(m)}.';
  static String spoken(int m) =>
      'In ${AheadTexts.metersSpoken(m)} gab es viele Unfälle. Sei dort besonders vorsichtig.';

  static String titleLimit(int kmh) => 'Vorsicht: höchstens $kmh';
  static String semanticsLimit(int kmh, int m) => 'Hinweis voraus. ${titleLimit(kmh)} in ${AheadTexts.meters(m)}.';
  static String spokenLimit(int kmh, int m) => '$title. ${AheadTexts.speakLimit(kmh, m)}.';

  static const switchTitle = 'Vorsicht-Hinweise';
  static const switchNote = 'Bei vielen Unfällen und wenn das Limit stark sinkt.';
  static const switchSemantics =
      'Vorsicht-Hinweise. Warnt vor Stellen mit vielen Unfällen und wenn du vor einem viel niedrigeren Limit zu schnell bist.';

  static const source =
      'Unfallstellen: © Statistische Ämter des Bundes und der Länder, Unfallatlas 2023 bis 2025 '
      '(unfallatlas.statistikportal.de), Datenlizenz Deutschland Namensnennung 2.0 (www.govdata.de/dl-de/by-2-0), '
      'Daten verändert. Nicht jede gefährliche Stelle ist erfasst.';
}
