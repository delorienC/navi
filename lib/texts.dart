import 'texts_guidance.dart';

/// Texts the user reads, as worded by Diana (specs from 2026-12-21).
class Texts {
  static const offlineBanner = 'Keine Verbindung, alte Route bleibt';
  static const offlineAnnouncement = 'Keine Verbindung. Die alte Route bleibt.';
  static const rerouteAnnouncement = 'Route wird neu berechnet';
  static const arrivedAnnouncement = 'Du hast dein Ziel erreicht';
  static const sendNotesSwitchTitle = 'Meldungen senden';
  static const sendNotesSwitchNote =
      'Gilt sofort für diese Fahrt. Aus: Meldungen, die noch warten, werden verworfen.';
  static String sendNotesSwitchSemantics(bool on) =>
      'Meldungen senden, ${on ? 'an' : 'aus'}. Gilt sofort für diese Fahrt.';
  static const sendNotesOffToast = 'Meldungen aus';
  static const sendNotesOnToast = 'Meldungen an';
  static const arrivedAutoEndHint = 'Die Navigation endet gleich von selbst.';
  static const searchErrorSuggestions =
      'Vorschläge gerade nicht verfügbar. Mit „Suchen“ auf der Tastatur kannst du trotzdem suchen.';
  static const searchErrorOffline = 'Suche nicht möglich. Prüfe die Internetverbindung.';
  static const searchErrorFailed = 'Suche gerade nicht möglich. Versuch es später noch einmal.';
  static const clearHistoryButton = 'Verlauf löschen';
  static const clearHistoryTitle = 'Verlauf löschen?';
  static const clearHistoryBody =
      'Die zuletzt gesuchten Ziele und der gespeicherte Rückweg werden von diesem Gerät entfernt. Zuhause und Arbeit bleiben.';
  static const clearHistoryYes = 'Löschen';
  static const clearHistoryNo = 'Abbrechen';
  static const clearHistoryDone = 'Verlauf gelöscht';
  static const clearHistoryFailed = 'Rückweg nicht gelöscht. Bitte noch einmal versuchen.';
  static const closureAnnouncement = 'Achtung, Sperrung auf deiner Route.';
  static const closureOnRoute = 'Sperrung auf deiner Route';
  static const jam = 'Stau';
  static const roadworks = 'Baustelle';
  static const closure = 'Sperrung';
  static const noGps = 'Kein GPS';
  static const legendTitle = 'Karte';
  static const legendOpen = 'Legende';
  static const legendRoute = 'Deine Route';
  static const legendAlternative = 'Andere Route';
  static const legendJam = 'Stau';
  static const legendSpeedLimit = 'Tempolimit laut OpenStreetMap';
  static const legendMotorway = 'Rosa Straßen sind Autobahnen, kein Stau.';
  static const trafficOnlyMotorways = 'Meldungen gibt es nur für Autobahnen.';
  static const trafficUnavailable = 'Verkehrsmeldungen gerade nicht verfügbar';
  static const disclaimerShort = 'Ohne Gewähr. Es gelten die Verkehrsschilder.';
  static const disclaimer =
      'Alle Angaben ohne Gewähr. Tempolimits stammen aus OpenStreetMap und können falsch oder veraltet sein. Es gelten immer die Verkehrsschilder und die Verkehrsregeln. Verkehrsmeldungen können veraltet sein. Bedien das Gerät nicht während der Fahrt.';
  static const attributionOsm = '© OpenStreetMap-Mitwirkende';
  static const attributionTraffic = 'Verkehrsdaten: Die Autobahn GmbH des Bundes';
  static const copyrightLink = 'openstreetmap.org/copyright';
  static const speedLimitLabel = 'Tempolimit laut OpenStreetMap';
  static const speedOwnLabel = 'Dein Tempo';
  static const close = 'Schließen';
  static const sheetUpdated = 'Stand';

  // End slider and speed limit signs (Diana, specs/diana-tempo.md)
  static const signFallbackLive = 'Tempolimit aus der Karte';
  static const signNoLimit = 'kein Limit';
  static const roadUrban = 'Ortschaft';
  static const roadRural = 'Landstraße';
  static const roadMotorway = 'Autobahn';
  static const legendManualSigns =
      'Schilder unten: Antippen setzt das Tempolimit selbst. Deine Angabe gilt vor der Karte. Tippe erneut zum Ausschalten.';
  static String signRow(String road) => 'Tempolimit setzen, $road';
  static String signGrey(int speed) => 'Tempolimit $speed setzen';
  static String signActive(int speed) => 'Tempolimit $speed, von dir gesetzt. Tippen zum Ausschalten.';
  static const signLiftGrey = 'Aufhebung setzen. Alle Streckenverbote enden.';
  static const signLiftActive = 'Aufhebung, von dir gesetzt. Tippen zum Ausschalten.';

  // Drive hints from the phone's motion sensors (texts by Diana).
  static const legendCurve =
      'Gelbes Symbol mit Kurve: Das Handy spürt starken Druck zur Seite. Etwas weniger Gas kann helfen.';
  static const legendBrake =
      'Warnblinker-Symbol: Du hast stark gebremst. Du kannst die Warnblinker einschalten.';
  static const legendSensorNote =
      'Das Handy schätzt diese Werte nur. Es muss fest in der Halterung sitzen, sonst stimmen sie nicht.';
  static const curveHintLabel = 'Kurve schnell gefahren. Etwas weniger Gas kann helfen.';
  static const brakeHintLabel = 'Starke Bremsung. Warnblinker einschalten möglich.';
  static const brakeAnnouncement = 'Warnblinker einschalten';

  // Map view while driving (texts by Diana).
  static const mapViewTitle = 'Kartenansicht';
  static const mapViewTooltip = 'Kartenansicht einstellen';
  static const menuMapView = 'Karte';
  static const menuHeadUp = 'Fahrtrichtung';
  static const menuHeadUpSemantics = 'Head-up-Anzeige';
  static const mapViewSemantics = 'Kartenansicht einstellen. Öffnet Zoom, Ausrichtung, Kartenstil, Nachtkarte und Darstellung.';
  static const mapZoomHeading = 'Zoom';
  static const mapZoomNear = 'Näher';
  static const mapZoomNormal = 'Normal';
  static const mapZoomFar = GuidanceTexts.goOn;
  static const mapZoomAutoNote = 'Je schneller du fährst, desto weiter zoomt die Karte heraus.';
  static const mapOrientationHeading = 'Ausrichtung';
  static const mapOrientationUp = 'Fahrtrichtung';
  static const mapOrientationNorth = 'Norden';
  static const mapOrientationUpLabel = 'Fahrtrichtung oben';
  static const mapOrientationNorthLabel = 'Norden oben';
  static const mapUpSwitch = 'Fahrtrichtung oben. Tippen dreht die Karte nach Norden.';
  static const mapNorthSwitch = 'Norden oben. Tippen dreht die Karte mit der Fahrt.';
  static const mapOrientationNote =
      'Bei Fahrtrichtung oben drehen sich die Ortsnamen mit. Bei Norden oben bleiben sie lesbar.';
  static const mapStyleHeading = 'Kartenstil';
  static const mapStylePale = 'Blass';
  static const mapStyleNormal = 'Normal';
  static const mapStyleNote =
      'Blass: Route und Schilder treten hervor. Normal: bunte Karte.';
  static const mapNightHeading = 'Nachtkarte';
  static const mapNightAutomatic = 'Automatisch';
  static const mapNightAutomaticLabel = 'Nachtkarte automatisch';
  static const mapNightAlways = 'Immer';
  static const mapNightAlwaysLabel = 'Nachtkarte immer an';
  static const mapNightNever = 'Nie';
  static const mapNightNeverLabel = 'Nachtkarte nie';
  static const mapNightNote = 'Automatisch: dunkel von Sonnenuntergang bis Sonnenaufgang an deinem Ort.';
  static String mapDarkFrom(String time) => 'Heute dunkel ab $time';
  static String mapDarkFromLabel(String time) => 'Die Karte wird heute um $time Uhr dunkel.';
  static String mapLightFrom(String time) => 'Wieder hell ab $time';
  static String mapLightFromLabel(String time) => 'Die Karte wird um $time Uhr wieder hell.';

  // "What it would cost" in the LED display (Diana, specs/diana-strafe.md)
  static const fineUnitPoints = 'P';
  static const fineUnitEuro = '€';
  static const fineUnitMonths = 'M';
  static String _points(int n) => n == 1 ? '1 Punkt' : '$n Punkte';
  static String _months(int n) => n == 1 ? '1 Monat' : '$n Monate';

  /// Whole label of the display: with the amount, read when touched.
  static String fineSemantics(int euro, int points, int months) {
    final parts = ['$euro Euro'];
    if (points > 0) parts.add('${_points(points)} in Flensburg');
    if (months > 0) parts.add('${_months(months)} Fahrverbot');
    final text = parts.length == 1
        ? parts.first
        : '${parts.sublist(0, parts.length - 1).join(', ')} und ${parts.last}';
    return 'Zu schnell. Das würde $text kosten.';
  }

  /// Said aloud when the step goes up: points and months only, no amount.
  static String fineAnnounce(int points, int months) => months > 0
      ? 'Das würde ${_points(points)} in Flensburg und ${_months(months)} Fahrverbot kosten.'
      : 'Das würde ${_points(points)} in Flensburg kosten.';
  static const fineSwitchTitle = 'Strafe anzeigen';
  static const fineSwitchNote =
      'Zeigt beim Zu-schnell-Fahren, was es laut Bußgeldkatalog kosten würde. Nur eine Rechnung, kein echtes Bußgeld.';
  static const fineSwitchSemantics =
      'Strafe anzeigen. Zeigt, was zu schnell laut Bußgeldkatalog kosten würde.';

  // Appearance (light / dark), texts by Diana (specs/diana-dark.md).
  static const appearanceHeading = 'Darstellung';
  static const appearanceLight = 'Hell';
  static const appearanceDark = 'Dunkel';
  static const appearanceSystem = 'Automatisch';
  static const appearanceLightLabel = 'Darstellung hell';
  static const appearanceDarkLabel = 'Darstellung dunkel';
  static const appearanceSystemLabel = 'Darstellung automatisch';
  static const appearanceNote =
      'Automatisch: Die App wird dunkel, wenn dein Handy oder die Karte dunkel ist.';
  static const legendAppearance =
      'Darstellung: Hell, Dunkel oder Automatisch. Gilt für die App, nicht für die Karte. Verkehrsschilder bleiben weiß mit rotem Rand.';

  // Menu top left, end button, speedometer (Diana, specs/diana-umbau.md)
  static const menuOpen = 'Menü';
  static const menuOpenSemantics =
      'Menü öffnen. Ton, Route, Ansicht und Kartenansicht. Schließt nach 5 Minuten von selbst.';
  static const menuCloseSemantics = 'Menü schließen';
  static const menuOpenedAnnouncement = 'Menü geöffnet';
  static const menuClosedAnnouncement = 'Menü geschlossen';
  static const endButton = 'Beenden';
  static const endButtonSemantics = 'Navigation beenden. Fragt vorher nach.';
  static const endConfirmTitle = 'Navigation beenden?';
  static const endConfirmBody = 'Die Route wird nicht mehr angezeigt.';
  static const endConfirmYes = 'Ja, beenden';
  static const endConfirmNo = 'Nein, weiterfahren';
  static const endDone = 'Navigation beendet';
  // LED speed display (Diana, specs/diana-led.md)
  static const ledUnit = 'KM/H';
  static const ledTooFast = 'ZU SCHNELL';
  static const ledCurve = 'KURVE';
  static const ledHazard = 'WARNUNG';
  static String ledSemantics(int speed, int? limit) => limit == null
      ? 'Dein Tempo: $speed Kilometer pro Stunde. Kein Tempolimit bekannt.'
      : 'Dein Tempo: $speed Kilometer pro Stunde. Tempolimit: $limit.';
  static const speedometerUnit = 'km/h';
  static String speedometerSemantics(int speed) => 'Dein Tempo: $speed Kilometer pro Stunde';
  static String speedometerWithLimitSemantics(int speed, int limit) =>
      'Dein Tempo: $speed Kilometer pro Stunde. Erlaubt: $limit.';
  static const speedometerNoSpeed = 'Tempo unbekannt';
  static const tooFastLabel = 'Zu schnell';
  static String tooFastSemantics(int limit) => 'Zu schnell. Erlaubt sind $limit.';
  static const lateralLabel = 'Kurve';
  static const brakeLabel = 'Bremsung';
  static const legendMenu =
      'Knopf oben links: Öffnet Ton, Route, Ansicht und Kartenansicht. Er schließt nach 5 Minuten von selbst.';
  static const legendEnd = 'Beenden unten rechts: Fragt vorher, ob du wirklich beenden willst.';
  static const legendSpeedometer =
      'Tacho: Zeigt dein Tempo. Zu schnell, Kurve und Warnung leuchten als Lampen darunter.';

  // Action bar, speed picker, reports on the map (Diana, specs/diana-umbau.md; Bau B)
  static const actionSpeedLimit = 'Tempolimit';
  static const actionRoadworks = 'Baustelle';
  static const actionClosure = 'Sperre';
  static const actionJam = 'Stau';
  static const actionBarSemantics = 'Meldungen: Tempolimit, Baustelle, Sperre und Stau';
  static const actionSpeedLimitSemantics = 'Tempolimit melden. Öffnet die Auswahl der Werte.';
  static const actionRoadworksSemantics = 'Baustelle melden. Öffnet die Auswahl der Werte.';
  static const actionClosureSemantics = 'Straßensperre vor dir melden und eine andere Route suchen.';
  static const actionJamSemantics = 'Stau vor dir melden und eine andere Route suchen.';
  static const actionActiveSuffix = 'Eingeschaltet.';
  static const speedPickerTitle = 'Welches Tempo gilt hier?';
  static const speedPickerTitleRoadworks = 'Welches Tempo gilt an der Baustelle?';
  static const speedGroupUrban = 'Ortschaft';
  static const speedGroupRural = 'Landstraße';
  static const speedGroupMotorway = 'Autobahn';
  static const speedPickerClose = 'Schließen';
  static const speedPickerCloseSemantics = 'Auswahl schließen, ohne etwas zu ändern';
  static String speedGroupSemantics(String group) => 'Tempolimits für $group';
  static String speedValueSemantics(int speed) => 'Tempolimit $speed setzen';
  static String speedValueActiveSemantics(int speed) =>
      'Tempolimit $speed, von dir gesetzt. Tippen zum Ausschalten.';
  static const speedLiftSemantics = 'Tempolimit aufheben. Alle Streckenverbote enden.';
  static const speedLiftActiveSemantics = 'Aufhebung, von dir gesetzt. Tippen zum Ausschalten.';
  static const roadworksOnMap = 'Baustelle von dir';
  static String roadworksOnMapSemantics(String speed) =>
      'Baustelle von dir gemeldet, Tempolimit $speed. Tippen zum Aufheben.';
  static const roadworksOnMapNoLimit = 'Baustelle von dir gemeldet. Tippen zum Aufheben.';
  static const roadworksLiftAsk = 'Baustelle aufheben?';
  static const roadworksLiftYes = 'Aufheben';
  static const roadworksLiftNo = 'Behalten';
  static const closureSet = 'Sperre gemeldet. Neue Route wird gesucht.';
  static const jamSet = 'Stau gemeldet. Neue Route wird gesucht.';
  static const detourFound = 'Neue Route gefunden';
  static const detourFoundAnnouncement = 'Neue Route gefunden. Du fährst jetzt außen herum.';
  static const detourNone = 'Keine andere Route gefunden';
  static const detourNoneBody = 'Es gibt keine Route, die die Stelle meidet. Die alte Route bleibt.';
  static const detourNoneAnnouncement = 'Keine andere Route gefunden. Die alte Route bleibt.';
  static const detourOffline = 'Keine Verbindung. Die alte Route bleibt.';
  static const detourTooClose = 'Du bist gleich da. Die Route bleibt.';
  // Detour over the next motorway exit (texts by Diana, spec ausfahrt.md)
  static const detourExitNoRef = 'Umleitung über die nächste Ausfahrt';
  static String detourExit(String distance) => 'Umleitung: nächste Ausfahrt in $distance';
  static String detourExitRef(String ref, String distance) =>
      'Umleitung: Ausfahrt $ref in $distance';
  static String detourExitName(String name, String distance) =>
      'Umleitung: Ausfahrt $name in $distance';
  static String detourExitSemantics(String distance, {String? ref, String? name, bool closure = false}) =>
      '${closure ? 'Sperre' : 'Stau'} gemeldet. Neue Route über die nächste Ausfahrt'
      '${ref != null ? ', Ausfahrt $ref' : name != null ? ', Ausfahrt $name' : ''}'
      ' in $distance. Rückgängig ist möglich.';
  static String detourExitAnnouncement({bool closure = false}) =>
      '${closure ? 'Sperre' : 'Stau'} gemeldet. Umleitung über die nächste Ausfahrt.';
  static const detourExitNoneAnnouncement = 'Keine Ausfahrt gefunden. Die alte Route bleibt.';
  static const detourExitNoneShort = 'Keine Ausfahrt gefunden. Die Route bleibt.';
  static const detourNoneShort = 'Keine andere Route gefunden. Die Route bleibt.';
  static const detourUndo = 'Rückgängig';
  static const detourRemove = 'Meldung aufheben';
  static const closureOnMap = 'Sperre von dir';
  static const jamOnMap = 'Stau von dir';
  static const closureOnMapSemantics = 'Sperre von dir gemeldet. Tippen zum Aufheben.';
  static const jamOnMapSemantics = 'Stau von dir gemeldet. Tippen zum Aufheben.';
  static const legendActionBar =
      'Knöpfe unten links: Tempolimit und Baustelle setzen ein Tempo selbst. Sperre und Stau suchen eine andere Route.';
  // Baustelle mit Ende (Diana)
  static const roadworksEnd = 'Baustelle Ende';
  static const roadworksEndSemantics =
      'Baustelle hier beenden. Das Tempolimit der Baustelle endet. Die Strecke bleibt auf der Karte.';
  static const roadworksEndDone = 'Baustelle zu Ende. Die Strecke bleibt auf der Karte.';
  static const speedPickerTitleRoadworksRunning = 'Baustelle läuft. Welches Tempo gilt jetzt?';
  static const actionRoadworksRunningSemantics =
      'Baustelle läuft. Öffnet die Auswahl, um das Tempo zu ändern oder die Baustelle zu beenden. Eingeschaltet.';
  static String speedValueRoadworksActiveSemantics(int speed) => 'Tempo $speed gilt in der Baustelle. Ausgewählt.';
  static const roadworksOnMapEnded = 'Baustelle von dir, zu Ende';
  static String roadworksOnMapEndedSemantics(String speed) =>
      'Baustelle von dir, zu Ende. Tempolimit war $speed. Tippen zum Aufheben.';
  static const roadworksOnMapEndedNoLimit = 'Baustelle von dir, zu Ende. Tippen zum Aufheben.';
  static const legendRoadworks =
      'Baustelle von dir: Tippe noch einmal auf Baustelle, um das Tempo zu ändern oder sie zu beenden. Die Strecke bleibt auf der Karte, bis du sie aufhebst.';

  // Text sent to OpenStreetMap (a public note; read by volunteers, also abroad).
  // German first, English second. Only what the driver entered. No claim about signs.
  // [time]: formatted date and time of the entry, e.g. '2026-12-21 14:05'.
  static const osmSignature = 'via Navi (experimentelle App)';
  static String osmNoteSpeed(int own, String map, String time) =>
      'Ein Fahrer hat hier $own km/h als Tempolimit angegeben (Karte: $map). Eigene Angabe, nicht geprüft, bitte vor Ort prüfen. [$time]\n'
      'A driver entered $own km/h as the speed limit here (map: $map). Own input, unverified, please check on site. [$time]\n'
      '$osmSignature';
  static String osmNoteSpeedTimed(int own, String map, String from, String to, String time) =>
      'Ein Fahrer hat hier $own km/h als Tempolimit angegeben, gültig von $from bis $to Uhr (Karte: $map). Eigene Angabe, nicht geprüft, bitte vor Ort prüfen. [$time]\n'
      'A driver entered $own km/h as the speed limit here, valid from $from to $to h (map: $map). Own input, unverified, please check on site. [$time]\n'
      '$osmSignature';
  static const osmNoteMapNone = 'kein Limit / no limit';
  static String osmNoteRoadworks(String? speed, String time) =>
      'Ein Fahrer hat hier eine Baustelle gemeldet${speed == null ? '' : ' (Tempolimit $speed km/h)'}. Eigene Angabe, nicht geprüft. [$time]\n'
      'A driver reported roadworks here${speed == null ? '' : ' (speed limit $speed km/h)'}. Own input, unverified. [$time]\n'
      '$osmSignature';
  static String osmNoteRoadworksEnded(String? speed, String time) =>
      'Ein Fahrer hat hier eine Baustelle gemeldet${speed == null ? '' : ' (Tempolimit $speed km/h)'} und ihr Ende angegeben. Eigene Angabe, nicht geprüft. [$time]\n'
      'A driver reported roadworks here${speed == null ? '' : ' (speed limit $speed km/h)'} and marked where they end. Own input, unverified. [$time]\n'
      '$osmSignature';
  static String osmNoteRoadworksGone(String time) =>
      'Ein Fahrer hat angegeben, dass hier keine Baustelle mehr ist. Eigene Angabe, nicht geprüft. [$time]\n'
      'A driver stated that there are no longer roadworks here. Own input, unverified. [$time]\n'
      '$osmSignature';
  static String osmNoteSpeedChanged(int own, String map, String time) =>
      'Ein Fahrer hat hier $own km/h angegeben und frühere Angaben ersetzt (Karte: $map). Eigene Angabe, nicht geprüft, bitte vor Ort prüfen. [$time]\n'
      'A driver entered $own km/h here, replacing earlier entries (map: $map). Own input, unverified, please check on site. [$time]\n'
      '$osmSignature';
  static String osmNoteClosure(String time) =>
      'Ein Fahrer hat hier eine Straßensperre gemeldet. Eigene Angabe, nicht geprüft. [$time]\n'
      'A driver reported a road closure here. Own input, unverified. [$time]\n'
      '$osmSignature';

  // Question before the drive (tap on "Starten")
  static const osmAskTitle = 'Meldungen an OpenStreetMap?';
  static const osmAskBody =
      'Wenn du während der Fahrt ein anderes Tempolimit, eine Baustelle oder eine Sperre angibst, kann Navi das an OpenStreetMap melden. '
      'Die Meldung ist öffentlich: Alle können sie lesen, mit Ort und Uhrzeit. Dein Name steht nicht dabei. '
      'Du kannst sie nicht zurücknehmen, wenn sie gesendet ist.';
  static const osmAskYes = 'Ja, melden';
  static const osmAskNo = 'Nein';
  static const osmAskNever = 'Nicht mehr fragen';
  static const osmAskYesSemantics = 'Ja. Meldungen während der Fahrt öffentlich an OpenStreetMap senden';
  static const osmAskNoSemantics = 'Nein. Auf dieser Fahrt nichts senden';
  static const osmAskNeverSemantics = 'Nicht mehr fragen. Die Antwort kannst du in den Einstellungen ändern';

  // Settings
  static const osmSettingAskTitle = 'Vor der Fahrt fragen';
  static const osmSettingAskInfo = 'Navi fragt dich beim Starten, ob Meldungen an OpenStreetMap gehen dürfen.';
  static const osmSettingAnswerTitle = 'Meldungen an OpenStreetMap';
  static const osmSettingAnswerInfo =
      'Gilt, wenn Navi nicht fragt. Meldungen sind öffentlich, mit Ort und Uhrzeit, ohne Namen, und nicht zurücknehmbar.';
  static const osmSettingSend = 'Senden';
  static const osmSettingDontSend = 'Nicht senden';
  static const osmSettingAskSemantics = 'Vor der Fahrt fragen. Schalter';

  // During the drive: small hint, sent 30 s after the entry, Undo still works until then
  static const osmPendingHint = 'Wird in 30 Sekunden an OpenStreetMap gemeldet. Rückgängig geht bis dahin.';
  static const osmPendingNoNet = 'Kein Netz. Navi meldet es später von selbst.';
  static const osmSentAnnouncement = 'An OpenStreetMap gemeldet';
  static const osmFailedLater = 'Meldung klappt gerade nicht. Navi versucht es später noch einmal.';

  // Tempo-Auswahl über den ganzen Bildschirm (Diana, Testfahrt 2026-12-21)
  static const pickerTitleLimit = 'Tempolimit';
  static const pickerTitleRoadworks = 'Baustelle';
  static const pickerSubtitle = 'Tippe auf das Tempo';
  static const pickerLift = 'Aufhebung';
  static const pickerCancel = 'Abbrechen';
  static String pickerSemantics(String title) =>
      '$title wählen. Tippe auf ein Tempo. Schließt nach wenigen Sekunden von selbst.';
  static String pickerValueSemantics(int speed, {required bool roadworks}) =>
      roadworks ? 'Baustelle $speed' : 'Tempolimit $speed';
  static const pickerCancelSemantics = 'Auswahl schließen ohne Tempo';
  static const pickerClosedAnnouncement = 'Auswahl geschlossen';
}
