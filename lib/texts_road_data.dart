/// Texts for loading the road data of the states (Diana). Nothing is spoken.
class RoadDataTexts {
  // (5) Setting / list
  static const title = 'Straßendaten';
  static const intro = 'Navi lädt die Straßendaten je Bundesland auf dein Handy. So kennt es Tempolimits auch ohne Netz.';
  static String stateLoaded(String land, String groesse, String stand) => '$land: geladen, Stand $stand, $groesse';
  static String stateInApp(String land) => '$land: in der App enthalten';
  static String stateNotLoaded(String land, String groesse) => '$land: nicht geladen, $groesse';
  static const load = 'Laden';
  static const delete = 'Löschen';
  static String deleteConfirmTitle(String land) => '$land löschen?';
  static const deleteConfirmBody = 'Die Daten werden vom Handy gelöscht. Du kannst sie später wieder laden.';
  static const deleteConfirmYes = 'Löschen';
  static const deleteConfirmNo = 'Abbrechen';
  static String deletedBanner(String land) => '$land gelöscht';
  static String semanticsState(String line) => line;                 // same text as shown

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
  static const consentNoBanner = 'Ohne Straßendaten bleibt Navi bei den Daten, die dabei sind.';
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
