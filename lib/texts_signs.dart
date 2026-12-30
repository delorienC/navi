/// Names of the signs added on 2026-12-23, as in the list beside the
/// picture; the "Read" ones are for screen readers.
class SignNames {
  static const skid = 'Rutschgefahr';
  static const danger = 'Gefahrstelle';
  static const rockfall = 'Steinschlag';
  static const oncoming = 'Gegenverkehr';
  static const pedestrians = 'Fußgänger';
  static const pedestriansRead = 'Achtung Fußgänger';
  static const narrow = 'Engstelle';
  static const narrowRight = 'Engstelle rechts';
  static const narrowLeft = 'Engstelle links';
  static const curveRight = 'Kurve rechts';
  static const curveLeft = 'Kurve links';
  static const doubleCurveRight = 'Doppelkurve rechts';
  static const doubleCurveRightRead = 'Doppelkurve, zuerst rechts';
  static const doubleCurveLeft = 'Doppelkurve links';
  static const doubleCurveLeftRead = 'Doppelkurve, zuerst links';
  static const jamDanger = 'Staugefahr';
  static const unevenRoad = 'Unebene Fahrbahn';
  static const chippings = 'Splitt';
  static const noUTurn = 'Wenden verboten';
  static const greenArrow = 'Grünpfeil';
  static const plateLeft = 'Zusatz: Pfeil links';
  static const plateLeftRead = 'Zusatztafel: Pfeil nach links';
  static const plateRight = 'Zusatz: Pfeil rechts';
  static const plateRightRead = 'Zusatztafel: Pfeil nach rechts';
  static const plateDangerLeft = 'Zusatz: Gefahr links';
  static const plateDangerLeftRead = 'Zusatztafel: Gefahr links';
  static const plateDangerRight = 'Zusatz: Gefahr rechts';
  static const plateDangerRightRead = 'Zusatztafel: Gefahr rechts';
  static const plateChippings = 'Zusatz: Rollsplitt';
  static const plateChippingsRead = 'Zusatztafel: Rollsplitt';
  static const parkingDisc = 'Parkscheibe';
  static const parkingDisc2h = 'Parkscheibe 2 Stunden';

  // Sign 282
  static const allEnd = 'Ende aller Streckenverbote';
  static const allEndTitle = 'Alle Streckenverbote zu Ende';
  static const allEndAlso = ['Ende aller Verbote', 'alle Verbote aufgehoben', 'alles aufgehoben'];
  static const allEndEffect =
      'Navi merkt sich: Hier enden Tempolimit und Überholverbot. Das ist das weiße Schild mit den grauen Strichen. '
      'Dein Limit verschwindet. Dafür gibt es 1 Punkt.';

  // Limit for the exit only
  static String exitBanner(int kmh) => 'Verstanden: $kmh in der Ausfahrt';
  static const exitTitle = 'Limit nur für die Ausfahrt';
  static const exitSay = 'Tempo 60 rechts';
  static const exitAlso = ['Tempo 60 links', 'Ausfahrt 60'];
  static const exitEffect =
      'Navi merkt sich die 60 für die Ausfahrt. Fährst du ab, gilt sie. Fährst du vorbei, passiert nichts.';

  // Deleting a limit
  static const limitRemoveTitle = 'Tempolimit löschen';
  static const limitRemoveSay = 'Tempolimit löschen';
  static const limitRemoveAlso = ['Tempolimit weg', 'Tempolimit entfernen', 'Tempo 50 löschen', 'kein Tempo 50'];
  static const limitRemoveEffect =
      'Navi löscht das alte gemerkte Limit, an dem du gerade bist oder eben '
      'vorbeigefahren bist. Eben Gesagtes nimmst du mit „Zurück“ weg. Für das Aufhebungsschild sag „Tempolimit Ende“.';
  static String limitRemovedBanner(int kmh) => kmh < 0 ? 'Alte Aufhebung gelöscht' : 'Altes Limit $kmh gelöscht';
  static const limitNoneBanner = 'Kein altes Limit hier. Eben Gesagtes: „Zurück“';
}
