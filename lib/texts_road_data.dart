/// Texts for loading the road data of the states. Nothing is spoken.
class RoadDataTexts {
  // (5) Setting / list
  static const title = 'Offline-Karten';
  static const intro =
      'Navi lädt Straßen und Karte je Bundesland auf dein Handy. So hast du auch ohne Netz Tempolimits, Routen und ein einfaches Kartenbild, ohne Häuser, Hausnummern und Feldwege. Die Zielsuche braucht weiter Netz.';
  static String stateLoaded(String land, String groesse, String stand) => '$land: geladen, Stand $stand, $groesse';
  static String stateWaiting(String land, String groesse) => '$land: wartet, $groesse';
  static String stateNotLoaded(String land, String groesse) => '$land: nicht geladen, $groesse';

  /// Loaded before Navi drew maps itself: only the roads are there.
  static String stateMapMissing(String land, String groesse) => '$land: Karte fehlt noch, $groesse';
  static const load = 'Laden';
  static const delete = 'Löschen';
  static String deleteConfirmTitle(String land) => '$land löschen?';
  static const deleteConfirmBody = 'Die Daten werden vom Handy gelöscht. Du kannst sie später wieder laden.';
  static const deleteConfirmYes = 'Löschen';
  static const deleteConfirmNo = 'Abbrechen';
  static String deletedBanner(String land) => '$land gelöscht';

  // A version without an address to load from: only deleting is left
  static const onlyDelete =
      'Diese Fassung kann keine Bundesländer laden oder aktualisieren. Die geladenen funktionieren weiter. Was du löschst, kannst du in dieser Fassung nicht zurückholen.';
  static const onlyDeleteEmpty = 'Kein Bundesland mehr geladen. Diese Fassung kann keins laden.';
  static String stateNoMap(String land, String groesse) => '$land: ohne Karte, $groesse';
  static const deleteForGoodBody =
      'Die Daten werden vom Handy gelöscht. In dieser Fassung kannst du sie nicht wieder laden.';
  static String deleteAllForGoodBody(String groesse) =>
      '$groesse werden vom Handy gelöscht. Ohne Netz hast du dann keine Karte, keine Tempolimits und keine neuen Routen. In dieser Fassung kannst du nichts davon wieder laden.';

  // The whole country at once
  static const whole = 'Ganz Deutschland';
  static String loadAll(String groesse) => 'Ganz Deutschland laden, $groesse';
  static String loadRest(String groesse) => 'Ganz Deutschland laden, noch $groesse';
  static String loadAllSemantics(String groesse) => 'Alle 16 Bundesländer laden, $groesse.';
  static String loadRestSemantics(String groesse) => 'Die fehlenden Daten laden, noch $groesse.';
  static const allHint = 'Am besten im WLAN laden und Navi offen lassen. Nach einer Unterbrechung geht es weiter.';
  static const allLoadingTitle = 'Ganz Deutschland wird geladen';
  static String allLoadingDetail(String land, int prozent, int fertig) =>
      '$land: $prozent Prozent · $fertig von 16 fertig';
  static String allLoadingSemantics(String land, int fertig) =>
      'Ganz Deutschland wird geladen. $fertig von 16 Bundesländern fertig, gerade $land.';
  static const cancelAllSemantics = 'Laden von ganz Deutschland abbrechen';
  static const allLoaded = 'Ganz Deutschland ist geladen';
  static const deleteAll = 'Alle löschen';
  static const deleteAllSemantics = 'Alle geladenen Bundesländer löschen';
  static const deleteAllTitle = 'Alle Offline-Karten löschen?';
  static String deleteAllBody(String groesse) =>
      '$groesse werden vom Handy gelöscht. Ohne Netz hast du dann keine Karte, keine Tempolimits und keine neuen Routen. Du kannst alles wieder laden.';
  static const allDeletedBanner = 'Offline-Karten gelöscht';
  static const mobileTitle = 'Ohne WLAN laden?';
  static String mobileBody(String groesse) => 'Du bist nicht im WLAN. Die $groesse gehen über deine mobilen Daten.';
  static const mobileYes = 'Trotzdem laden';

  // (1) While loading (banner/strip), with and without percent
  static String loading(String land) => '$land wird geladen';
  static String loadingPercent(String land, int prozent) => '$land wird geladen, $prozent Prozent';
  static String loadingSemantics(String land) => '$land wird geladen. Du kannst weiterfahren.';

  // (2) Before the first load (dialog)
  static const consentTitle = 'Offline-Karten laden?';
  static const consentBody =
      'Wenn du zustimmst, lädt Navi auch später fehlende Bundesländer auf deiner Route von selbst, auch über mobile Daten. Die Daten liegen bei GitHub, einem Dienst in den USA. GitHub sieht deine IP-Adresse und welches Bundesland du lädst. Es sieht nicht, wo du fährst. Navi lädt immer ganze Bundesländer.';
  static const consentYes = 'Zustimmen';
  static const consentNo = 'Ablehnen';
  static const consentNoBanner = 'Ohne Offline-Karten braucht Navi unterwegs Netz.';

  // (3) Results
  static String done(String land) => '$land ist geladen';
  static String interrupted(String land) => '$land wurde unterbrochen. Navi macht später weiter.';
  static String corrupt(String land) => '$land ist beschädigt. Navi lädt es neu.';
  static String failed(String land) => '$land konnte nicht geladen werden. Navi versucht es später noch einmal.';

  // (4) New version
  static String updateAvailable(String land) => 'Neuer Stand für $land. Laden?';
  static String updateSizeNote(String groesse) => 'Größe: $groesse';
  static const updateWifiNote = 'Ohne WLAN fragt Navi nur. Es lädt nichts von selbst.';
  static const updateYes = 'Laden';
  static const updateLater = 'Später';
  static const updateLoadedBanner = 'Stand aktualisiert';

  // (6) Sources window: ODbL line for the loaded files
  static const odblLine =
      'Karten- und Straßendaten: © OpenStreetMap-Mitwirkende, Lizenz ODbL 1.0. Bereitgestellt von Geofabrik, hier verkleinert und je Bundesland geteilt. Stand: {stand}.';
  static const odblLinkLabel = 'Lizenz ODbL 1.0';
  static const odblSemantics =
      'Quelle der Karten- und Straßendaten: OpenStreetMap-Mitwirkende, Lizenz ODbL 1.0, bereitgestellt von Geofabrik.';

  static const notOnPhone = 'Ohne Netz fehlen die Daten für Start oder Ziel.';
  static const notOnPhoneHint = 'Lade das Bundesland unter „Offline-Karten“, solange du Netz hast.';
  static String used(String groesse) => 'Belegt: $groesse';
  static const cancel = 'Laden abbrechen';
  static String cancelSemantics(String land) => 'Laden von $land abbrechen';
}
