/// Texts for loading the road data of the states (Diana). Nothing is spoken.
class RoadDataTexts {
  // (5) Setting / list
  static const title = 'Straßendaten';
  static const intro = 'Navi lädt die Straßendaten je Bundesland auf dein Handy. Damit kennt es Tempolimits und kann Routen auch ohne Netz berechnen. '
      'Auch die Auswahl von der schnellsten bis zur schönsten Route braucht diese Daten. Kartenbild und Zielsuche brauchen weiter Netz.';
  static String stateLoaded(String land, String groesse, String stand) => '$land: geladen, Stand $stand, $groesse';
  static String stateWaiting(String land, String groesse) => '$land: wartet, $groesse';
  static String stateNotLoaded(String land, String groesse) => '$land: nicht geladen, $groesse';
  static const load = 'Laden';
  static const delete = 'Löschen';
  static String deleteConfirmTitle(String land) => '$land löschen?';
  static const deleteConfirmBody = 'Die Daten werden vom Handy gelöscht. Du kannst sie später wieder laden.';
  static const deleteConfirmYes = 'Löschen';
  static const deleteConfirmNo = 'Abbrechen';
  static String deletedBanner(String land) => '$land gelöscht';
  static String semanticsState(String line) => line;                 // same text as shown

  // The whole country at once
  static const whole = 'Ganz Deutschland';
  static String loadAll(String groesse) => 'Ganz Deutschland laden, $groesse';
  static String loadRest(String groesse) => 'Ganz Deutschland laden, noch $groesse';
  static String loadAllSemantics(String groesse) => 'Alle 16 Bundesländer laden, $groesse.';
  static String loadRestSemantics(String groesse) => 'Die fehlenden Bundesländer laden, noch $groesse.';
  static const allHint = 'Am besten im WLAN laden und Navi offen lassen. Nach einer Unterbrechung geht es weiter.';
  static const allLoadingTitle = 'Ganz Deutschland wird geladen';
  static String allLoadingDetail(String land, int prozent, int fertig) => '$land: $prozent Prozent · $fertig von 16 fertig';
  static String allLoadingSemantics(String land, int fertig) =>
      'Ganz Deutschland wird geladen. $fertig von 16 Bundesländern fertig, gerade $land.';
  static const cancelAllSemantics = 'Laden von ganz Deutschland abbrechen';
  static const allLoaded = 'Ganz Deutschland ist geladen';
  static const deleteAll = 'Alle löschen';
  static const deleteAllSemantics = 'Alle geladenen Bundesländer löschen';
  static const deleteAllTitle = 'Alle Straßendaten löschen?';
  static String deleteAllBody(String groesse) =>
      '$groesse werden vom Handy gelöscht. Ohne Netz hat Navi dann keine Tempolimits und keine Routen. Du kannst die Daten später wieder laden.';
  static const allDeletedBanner = 'Straßendaten gelöscht';
  static const mobileTitle = 'Ohne WLAN laden?';
  static String mobileBody(String groesse) => 'Du bist nicht im WLAN. Die $groesse gehen über deine mobilen Daten.';
  static const mobileYes = 'Trotzdem laden';

  // (1) While loading (banner/strip), with and without percent
  static String loading(String land) => '$land wird geladen';
  static String loadingPercent(String land, int prozent) => '$land wird geladen, $prozent Prozent';
  static String loadingSemantics(String land) => '$land wird geladen. Du kannst weiterfahren.';
  static String loadingFirst(String land) => '$land wird zuerst entlang deiner Route geladen';   // optional when the route leads there

  // (2) Before the first load (dialog)
  static const consentTitle = 'Straßendaten laden?';
  static const consentBody =
      'Wenn du zustimmst, lädt Navi auch später fehlende Bundesländer auf deiner Route von selbst, auch über mobile Daten. Die Daten liegen bei GitHub, einem Dienst in den USA. GitHub sieht deine IP-Adresse und welches Bundesland du lädst. Es sieht nicht, wo du fährst. Navi lädt immer ganze Bundesländer.';
  static const consentYes = 'Zustimmen';
  static const consentNo = 'Ablehnen';
  static const consentNoBanner = 'Ohne Straßendaten braucht Navi unterwegs Netz.';
  static const consentSemantics = 'Frage: Straßendaten laden? Navi lädt auch später von selbst, auch über mobile Daten. GitHub sieht deine IP-Adresse und das Bundesland.';

  // (3) Results
  static String done(String land) => '$land ist geladen';
  static String interrupted(String land) => '$land wurde unterbrochen. Navi macht später weiter.';
  static String corrupt(String land) => '$land ist beschädigt. Navi lädt es neu.';
  static String failed(String land) => '$land konnte nicht geladen werden. Navi versucht es später noch einmal.';
  static String doneSemantics(String land) => '$land ist geladen.';

  // (4) New version
  static String updateAvailable(String land) => 'Neuer Stand für $land. Laden?';
  static String updateSizeNote(String groesse) => 'Größe: $groesse';
  static const updateWifiNote = 'Ohne WLAN fragt Navi nur. Es lädt nichts von selbst.';
  static const updateYes = 'Laden';
  static const updateLater = 'Später';
  static String updateSemantics(String land, String groesse) => 'Neuer Stand für $land verfügbar, $groesse. Laden oder später.';
  static const updateLoadedBanner = 'Stand aktualisiert';

  // (6) Sources window: ODbL line for the loaded files
  static const odblLine =
      'Straßendaten: © OpenStreetMap-Mitwirkende, Lizenz ODbL 1.0. Bereitgestellt von Geofabrik, hier verkleinert und je Bundesland geteilt. Stand: {stand}.';
  static const odblLinkLabel = 'Lizenz ODbL 1.0';
  static const odblSemantics = 'Quelle der Straßendaten: OpenStreetMap-Mitwirkende, Lizenz ODbL 1.0, bereitgestellt von Geofabrik.';

  // Additions (Diana)
  static const notOnPhone = 'Ohne Netz fehlen die Daten für Start oder Ziel.';
  static const notOnPhoneHint = 'Lade das Bundesland unter „Straßendaten“, solange du Netz hast.';
  static String used(String groesse) => 'Belegt: $groesse';
  static const cancel = 'Laden abbrechen';
  static String cancelSemantics(String land) => 'Laden von $land abbrechen';
}
