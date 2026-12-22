/// Texts of the "Ortschaft" command (Diana, specs/diana-voraus.md Teil G).
/// Spoken lines hold no command word.
class TownTexts {
  static const startSpoken = 'Im Ort gilt 50';
  static const endSpoken = 'Hier gilt die 50 nicht mehr';
  static const pillStart = 'Verstanden: Ortschaft';
  static const pillEnd = 'Verstanden: Ortschaft Ende';
  static const endedSemantics = 'Ortschaft beendet';
  static const townSignSemantics = 'Ortschaft, hier gilt 50';
  static const townEndedSignSemantics = 'Ortschaft zu Ende';

  static const startTitle = 'Ortschaft beginnt';
  static const startSay = 'Ortschaft';
  static const startAlso = ['Ortschaft Anfang', 'Ort', 'Ortseingang'];
  static const startEffect = 'Navi nimmt 50 als Limit. Es gilt im ganzen Ort, auch wenn du abbiegst. Den Ortsrand merkt sich Navi für den Rückweg.';
  static const endTitle = 'Ortschaft endet';
  static const endSay = 'Ortschaft Ende';
  static const endAlso = ['Ortsende', 'Ortsausgang', 'Ortschaft zu Ende'];
  static const endEffect =
      'Die 50 gilt nicht mehr. Navi zeigt erst wieder ein Limit, wenn du eins sagst oder die Karte ein neues kennt. Den Ortsrand merkt sich Navi für den Rückweg.';
  static const tipTown =
      'Die Ortschaft endet auch von selbst, wenn du auf die Autobahn fährst oder die Navigation endet.';
  static const tipTownBack =
      'Navi merkt sich den Ortsrand. Auf dem Rückweg beginnt und endet die Ortschaft von selbst.';
  static const townStartedAutoSemantics = 'Ortschaft beginnt';
  static const townEndedAutoSemantics = 'Ortschaft zu Ende';
  static const legendBorder =
      'Kleine gelbe Tafel an der Ortsgrenze: hier beginnt oder endet der Ort, je nach Fahrtrichtung. Durchgestrichen: Ende.';
  static const borderStartSemantics = 'Ortsgrenze, Anfang';
  static const borderEndSemantics = 'Ortsgrenze, Ende';
  static const legendTown = 'Gelbes Ortsschild: Ortschaft, hier gilt 50.';
  static const legendTownEnded = 'Gelbe Tafel, durchgestrichen: Ortschaft zu Ende.';
}
