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
  static const endSliderLabel = 'Zum Beenden schieben';
  static const endSliderSemantics =
      'Navigation beenden. Zum Beenden nach rechts wischen oder doppeltippen und halten.';
  static const endSliderDone = 'Navigation beendet';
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
  // Diana: the "Mehr" sign of the speed sign row and its grid.
  static const moreSignLabel = 'Mehr';
  static const moreSignSemantics = 'Mehr Tempolimits. Öffnet eine Auswahl mit weiteren Werten.';
  static String moreSignSemanticsSet(String speed) =>
      'Mehr Tempolimits. Tempolimit $speed, von dir gesetzt. Öffnet eine Auswahl mit weiteren Werten.';
  static const moreGridTitle = 'Weitere Tempolimits';
  static const moreGridCloseSemantics = 'Auswahl schließen, ohne etwas zu ändern';
}
