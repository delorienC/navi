/// Texts of the screens and widgets. Each sentence stands here or in one of the
/// other text files, so that a change reaches every place that shows it.
class ScreenTexts {
  static const appName = 'Navi';

  // Search and saved places.
  static const searchHint = 'Hier suchen';
  static const home = 'Zuhause';
  static const work = 'Arbeit';
  static const searchPrompt = 'Adresse, Ort oder Geschäft eingeben';
  static const searchTip = 'Tipp: Lange auf die Karte drücken setzt ein Ziel.';
  static const nothingFound = 'Nichts gefunden';
  static const savedAsHome = 'Als Zuhause gespeichert';
  static const savedAsWork = 'Als Arbeit gespeichert';
  static const saveAsHome = 'Als Zuhause speichern';
  static const saveAsWork = 'Als Arbeit speichern';
  static const searching = 'Wird gesucht …';
  static const markedPlace = 'Markierter Ort';
  static const unnamedPlace = 'Unbenannter Ort';

  // Position.
  static const serviceOff = 'Standortdienste sind ausgeschaltet.';
  static const switchOn = 'Einschalten';
  static const accessDenied = 'Standortzugriff wurde verweigert.';
  static const settings = 'Einstellungen';
  static const accessNeeded = 'Die App braucht deinen Standort für die Navigation.';
  static const waitingForPosition = 'Warte auf GPS-Position …';
  static const waitingForGps = 'Warte auf GPS …';
  static const noPosition = 'Standort nicht verfügbar. Bitte Standortzugriff erlauben.';
  static const trackingTitle = 'Navigation aktiv';
  static const trackingText = 'Die Route wird weiter verfolgt.';

  // Ways to travel.
  static const bicycle = 'Fahrrad';
  static const onFoot = 'Zu Fuß';
  static const bikeShort = 'Rad';
  static const footShort = 'Fuß';

  // Destination sheet.
  static const retry = 'Erneut';
  static const showOnMap = 'Auf Karte zeigen';
  static const start = 'Starten';
  static const steps = 'Schritte';
  static const simulate = 'Fahrt simulieren';
  static String ahead(String distance) => '$distance voraus';
  static String more(int count) => '+$count weitere';
  static String arrivalAt(String clock) => 'Ankunft $clock';

  // While driving.
  static const now = 'jetzt';
  static const then = 'Dann';
  static const overview = 'Übersicht';
  static const simulation = 'Simulation';
  static const simulationShort = 'SIM';
  static const myPosition = 'Mein Standort';
  static const alignNorth = 'Nach Norden ausrichten';
  static const centre = 'Zentrieren';
  static const micHearsWord = 'Mikrofon hört ein Wort';
  static const micListens = 'Mikrofon hört zu';
  static const headsetHearsWord = 'Bluetooth hört ein Wort';
  static const headsetListens = 'Bluetooth hört zu';

  // Head-up view.
  static const showNormal = 'Normal anzeigen';
  static const mirror = 'Spiegeln';
  static const headUpHint =
      'Befestige das Handy fest und flach unter der Windschutzscheibe, '
      'die Oberkante zur Scheibe. Bedienen nur bei stehendem Fahrzeug. '
      'Stört die Spiegelung die Sicht, schalte sie aus.';
  static const understood = 'Verstanden';
  static String kmh(int speed) => '$speed km/h';

  // Sources and reports.
  static const sourcesTitle = 'Quellen und Hinweise';
  static const attributionShort = '© OpenStreetMap';
  static const attributionShortTraffic = '© OpenStreetMap · Autobahn GmbH';
  static const otherSources = 'Routing: OSRM/FOSSGIS · Suche: Photon/Nominatim';
  static const noDetails = 'Keine weiteren Angaben.';
  static String since(String day, String clock) => 'Seit $day$clock';

  // Words painted on traffic signs.
  static const twoHours = '2 Std.';
  static const loseGravel = 'Rollsplitt';
  static const stop = 'STOP';
  static const zone = 'ZONE';
}
