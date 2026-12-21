/// Texts the user reads, as worded by Diana (specs from 2026-12-21).
class Texts {
  static const offlineBanner = 'Keine Verbindung, alte Route bleibt';
  static const offlineAnnouncement = 'Keine Verbindung. Die alte Route bleibt.';
  static const rerouteAnnouncement = 'Route wird neu berechnet';
  static const arrivedAutoEndHint = 'Die Navigation endet gleich von selbst.';
  static const searchErrorSuggestions =
      'Vorschläge gerade nicht verfügbar. Mit „Suchen“ auf der Tastatur kannst du trotzdem suchen.';
  static const searchErrorOffline = 'Suche nicht möglich. Prüfe die Internetverbindung.';
  static const searchErrorFailed = 'Suche gerade nicht möglich. Versuch es später noch einmal.';
  static const clearHistoryButton = 'Verlauf löschen';
  static const clearHistoryTitle = 'Verlauf löschen?';
  static const clearHistoryBody =
      'Alle zuletzt gesuchten Ziele werden von diesem Gerät entfernt. Zuhause und Arbeit bleiben.';
  static const clearHistoryYes = 'Löschen';
  static const clearHistoryNo = 'Abbrechen';
  static const clearHistoryDone = 'Verlauf gelöscht';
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
  static const legendJam = 'Stau oder Gefahr';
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
  static const signBlinkLive = 'Tempolimit prüfen';
  static const signFallbackLive = 'Tempolimit aus der Karte';
  static const signNoLimit = 'kein Limit';
  static const roadUrban = 'Ortschaft';
  static const roadRural = 'Landstraße';
  static const roadMotorway = 'Autobahn';
  static const legendManualSigns =
      'Schilder unten: Antippen setzt das Tempolimit selbst. Blinkt ein Schild, hat die Karte ein anderes Limit. Tippe erneut, um deins zu behalten.';
  static String signRow(String road) => 'Tempolimit setzen, $road';
  static String signGrey(int speed) => 'Tempolimit $speed setzen';
  static String signActive(int speed) => 'Tempolimit $speed, von dir gesetzt. Tippen zum Ausschalten.';
  static String signBlinking(int speed, String osm) =>
      'Tempolimit $speed, prüfen. Die Karte meldet jetzt $osm. Tippen, um $speed zu behalten.';
  static const signLiftGrey = 'Aufhebung setzen. Alle Streckenverbote enden.';
  static const signLiftActive = 'Aufhebung, von dir gesetzt. Tippen zum Ausschalten.';
  static String signLiftBlinking(String osm) =>
      'Aufhebung, prüfen. Die Karte meldet jetzt $osm. Tippen, um die Aufhebung zu behalten.';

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
  static const mapViewSemantics = 'Kartenansicht einstellen. Öffnet Zoom, Ausrichtung, Kartenstil und Darstellung.';
  static const mapZoomHeading = 'Zoom';
  static const mapZoomNear = 'Näher';
  static const mapZoomNormal = 'Normal';
  static const mapZoomFar = 'Weiter';
  static const mapZoomAutoNote = 'Je schneller du fährst, desto weiter zoomt die Karte heraus.';
  static const mapOrientationHeading = 'Ausrichtung';
  static const mapOrientationUp = 'Fahrtrichtung';
  static const mapOrientationNorth = 'Norden';
  static const mapOrientationUpLabel = 'Fahrtrichtung oben';
  static const mapOrientationNorthLabel = 'Norden oben';
  static const mapStyleHeading = 'Kartenstil';
  static const mapStylePale = 'Blass';
  static const mapStyleNormal = 'Normal';
  static const mapStyleNight = 'Nacht';
  static const mapStyleNote =
      'Blass: Route und Schilder treten hervor. Normal: bunte Karte. Nacht: dunkel.';

  // Appearance (light / dark), texts by Diana (specs/diana-dark.md).
  static const appearanceHeading = 'Darstellung';
  static const appearanceLight = 'Hell';
  static const appearanceDark = 'Dunkel';
  static const appearanceSystem = 'Wie Handy';
  static const appearanceLightLabel = 'Darstellung hell';
  static const appearanceDarkLabel = 'Darstellung dunkel';
  static const appearanceSystemLabel = 'Darstellung wie am Handy eingestellt';
  static const appearanceNote =
      'Wie Handy: Die App wird dunkel, wenn dein Handy dunkel eingestellt ist. Der Kartenstil bleibt, wie du ihn gewählt hast.';
  static const legendAppearance =
      'Darstellung: Hell, Dunkel oder Wie Handy. Das gilt für die ganze App. Verkehrsschilder bleiben weiß mit rotem Rand.';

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
  static const detourOffline = 'Neue Route nicht möglich. Prüfe die Internetverbindung.';
  static const detourTooClose = 'Das Ziel ist gleich da. Keine andere Route nötig.'; // Bau B, Diana bitte prüfen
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

  // After the drive: list of own entries, optional note to OpenStreetMap (Diana, specs/diana-osm.md)
  static const osmListTitle = 'Deine Angaben von dieser Fahrt';
  static const osmListIntro =
      'Hier siehst du, wo du etwas anderes angegeben hast als die Karte. Du kannst der Karte dabei helfen und diese Stellen melden. Das ist freiwillig.';
  static const osmPublicNotice =
      'Achtung: Eine Meldung ist öffentlich. Alle können sie lesen, mit Ort und Uhrzeit. Sie lässt sich nicht zurücknehmen.';

  // Rows, one per kind. Values are shown as "50" or "30" (km/h added in the text).
  static String osmRowSpeed(int own, String map) =>
      'Tempolimit: Du hast $own km/h angegeben, die Karte sagt $map.';
  static const osmRowSpeedMapNone = 'kein Limit';
  static String osmRowRoadworks(String speed) =>
      'Baustelle mit Tempolimit $speed km/h, von dir gemeldet.';
  static const osmRowRoadworksNoLimit = 'Baustelle, von dir gemeldet.';
  static String osmRowRoadworksEnded(String speed) =>
      'Baustelle mit Tempolimit $speed km/h, von dir gemeldet. Du hast ihr Ende angegeben.';
  static const osmRowRoadworksEndedNoLimit = 'Baustelle, von dir gemeldet. Du hast ihr Ende angegeben.';
  static const osmRowClosure = 'Straßensperre, von dir gemeldet.';

  // Checkbox and buttons
  static const osmCheckLabel = 'An OpenStreetMap melden';
  static const osmCheckSemanticsOff = 'An OpenStreetMap melden. Ausgeschaltet. Tippen zum Einschalten.';
  static const osmCheckSemanticsOn = 'An OpenStreetMap melden. Eingeschaltet. Tippen zum Ausschalten.';
  static String osmRowSemantics(String row, bool checked) =>
      '$row ${checked ? 'Wird gemeldet.' : 'Wird nicht gemeldet.'}';
  static String osmSendCount(int n) => n == 1 ? '1 Meldung senden' : '$n Meldungen senden';
  static const osmSendSemantics = 'Ausgewählte Stellen öffentlich an OpenStreetMap senden';
  static const osmSendDisabledSemantics = 'Senden nicht möglich. Wähle zuerst mindestens eine Stelle aus.';
  static const osmSkip = 'Nicht senden';
  static const osmSkipSemantics = 'Nichts senden und die Liste schließen';
  static const osmSending = 'Wird gesendet …';
  static const osmSendingAnnouncement = 'Meldungen werden gesendet';

  // Result
  static const osmSuccess = 'Danke! Deine Meldung ist bei OpenStreetMap.';
  static String osmSuccessCount(int n) =>
      n == 1 ? 'Danke! Deine Meldung ist bei OpenStreetMap.' : 'Danke! Deine $n Meldungen sind bei OpenStreetMap.';
  static const osmSuccessAnnouncement = 'Gesendet. Danke.';
  static const osmSuccessLink = 'Meldung ansehen';
  static const osmErrorOffline =
      'Senden nicht möglich. Du hast keine Internetverbindung. Versuch es noch einmal, wenn du wieder Netz hast.';
  static const osmErrorRejected =
      'OpenStreetMap hat die Meldung nicht angenommen. Versuch es später noch einmal.';
  static const osmErrorFailed = 'Senden hat nicht geklappt. Versuch es später noch einmal.';
  static const osmErrorPartial = 'Nicht alle Meldungen sind angekommen. Die übrigen kannst du noch einmal senden.';
  static const osmErrorAnnouncement = 'Senden hat nicht geklappt';
  static const osmRetry = 'Noch einmal senden';
  static const osmDone = 'Fertig';

  // Text sent to OpenStreetMap (a public note; read by volunteers, also abroad).
  // German first, English second. Only what the driver entered. No claim about signs.
  // [time]: formatted date and time of the entry, e.g. '2026-12-21 14:05'.
  static const osmSignature = 'via Navi (experimentelle App)';
  static String osmNoteSpeed(int own, String map, String time) =>
      'Ein Fahrer hat hier $own km/h als Tempolimit angegeben (Karte: $map). Eigene Angabe, nicht geprüft, bitte vor Ort prüfen. [$time]\n'
      'A driver entered $own km/h as the speed limit here (map: $map). Own input, unverified, please check on site. [$time]\n'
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
  static String osmNoteClosure(String time) =>
      'Ein Fahrer hat hier eine Straßensperre gemeldet. Eigene Angabe, nicht geprüft. [$time]\n'
      'A driver reported a road closure here. Own input, unverified. [$time]\n'
      '$osmSignature';

  // Count in title area
  static String osmCount(int n) => n == 1 ? '1 Stelle' : '$n Stellen';
  static String osmCountSemantics(int n) => n == 1 ? 'Eine Stelle in der Liste' : '$n Stellen in der Liste';
  static const osmTitleSemantics = 'Deine Angaben von dieser Fahrt. Überschrift.';
  static const osmPublicNotice2 =
      'Du brauchst dafür kein Konto. Die Meldung ist dann ohne deinen Namen.';

  // Place line under each row: street and time; fallback without street name
  static String osmPlace(String street, String time) => '$street · $time Uhr';
  static String osmPlaceUnknown(String time) => 'Ort auf der Karte · $time Uhr';

  // One-time question before the first send (button "Abbrechen" is preselected)
  static const osmConfirmTitle = 'Öffentlich senden?';
  static const osmConfirmBody =
      'Deine Meldung steht danach öffentlich bei OpenStreetMap, mit Ort und Uhrzeit. Alle können sie lesen. Du kannst sie nicht zurücknehmen.';
  static const osmConfirmYes = 'Senden';
  static const osmConfirmNo = 'Abbrechen';
  static const osmConfirmSemantics = 'Meldung öffentlich senden. Nicht rücknehmbar. Abbrechen ist vorgewählt.';

  // Send button with counter (replaces osmSend)
  static String osmSendCountSemantics(int n) =>
      n == 1 ? '1 Meldung öffentlich an OpenStreetMap senden' : '$n Meldungen öffentlich an OpenStreetMap senden';

  // Partial success
  static String osmPartial(int ok, int total) =>
      '$ok von $total gesendet. ${total - ok == 1 ? 'Eine Meldung ist' : '${total - ok} Meldungen sind'} nicht angekommen.';
  static const osmNotSent = 'Nicht gesendet';
  static const osmNotSentSemantics = 'Diese Stelle ist nicht gesendet worden.';
  static const osmRetryButton = 'Noch einmal versuchen';
  static const osmCloseButton = 'Schließen';
  static String osmPartialAnnouncement(int ok, int total) => '$ok von $total gesendet';

  // Success page
  static const osmDoneSemantics = 'Fertig. Schließt die Seite.';
  static const osmSuccessLinkSemantics = 'Meldung bei OpenStreetMap im Browser ansehen';
  static const osmErrorOfflineAnnouncement = 'Keine Verbindung. Nichts gesendet.';
}
