/// Texts of the game mode (Diana). No spoken text may hold the word "Schild",
/// "Spielemodus" or "Korrektur": the microphone could take it for a command.
class GameTexts {
  // Menu switch
  static const switchTitle = 'Spielemodus';
  static const switchNote = 'Schilder ansagen, Punkte sammeln';
  static String switchSemantics(bool on) =>
      'Spielemodus, ${on ? 'an' : 'aus'}. Du sagst Schilder an und bekommst Punkte.';
  static const onBanner = 'Spielemodus an';
  static const offBanner = 'Spielemodus aus';
  static const needsMic = 'Zum Spielen muss das Mikrofon an sein.';

  // Confirmation of a sign
  static String understood(String what) => 'Verstanden: $what';
  static String saved(List<String> names) =>
      '${names.join(' und ')}${names.any((n) => n.endsWith(_entered)) ? '' : ' gespeichert'}';
  static const already = 'Schon gespeichert';
  static String removed(String name) => '$name gelöscht';
  static const nothingFound = 'Nichts gefunden';
  static String nothingToRemove(String name) => 'Nichts gespeichert: $name';
  static const noPosition = 'Noch keine Position';
  static String moved(List<String> names, int meters) => '${saved(names)}, $meters Meter weiter hinten';

  // Where an entry said with "minus" lies (the board beside the map).
  static const behindBoardTitle = 'Eingetragen';
  static String behindBoardDetail(String name, int meters) => '$name, $meters Meter hinter dir';
  static String behindShown(int m) => '$m m hinter dir';
  static String behindSemantics(int m) => '$m Meter hinter dir';
  static const behindBoardSemantics = 'Eintrag gesetzt. Er liegt auf der Karte.';
  static const undoneBanner = 'Zurückgenommen, 1 Punkt weniger';
  static const tooFarBanner = 'Mehr als 500 Meter geht nicht';
  static const tooFarSpoken = 'Zu weit weg';

  // Score
  static String points(int n) => n == 1 ? '1 Punkt' : '$n Punkte';
  static String scoreLine(int today) => 'Heute: ${points(today)}';
  static String scoreSemantics(int today) => 'Heute ${points(today)}.';

  // End of the drive
  static String endSpoken(int n) => 'Du hast heute ${points(n)} gemacht';
  static String endTitle(int n) => 'Heute ${points(n)}';
  static const today = 'Heute';
  static const digitalSignLines = ('Digitale', 'Anzeige');

  /// This trip under today's points; null if there is nothing to tell.
  static String? tripDetail(int signs, int corrections) => _trip(signs, corrections, ', ');
  static String? tripDetailRead(int signs, int corrections) {
    final line = _trip(signs, corrections, ' und ');
    return line == null ? null : '$line.';
  }

  static String? _trip(int signs, int corrections, String and) {
    final parts = [
      if (signs > 0) signs == 1 ? '1 Schild' : '$signs Schilder',
      if (corrections > 0) corrections == 1 ? '1 Korrektur' : '$corrections Korrekturen',
    ];
    return parts.isEmpty ? null : 'Diese Fahrt: ${parts.join(and)}';
  }

  static const endCloseButton = 'Schließen';

  // The lights themselves
  static const pageLightSay = 'Ampel';
  static const pageLightAlso = ['Ampel hier', 'Ampel bitte'];
  static const pageLightEffect =
      'Navi trägt die Ampel an dieser Stelle ein. Sag danach weitere Schilder, ohne „Schild“, zum Beispiel '
      '„Ampel, Vorfahrtsstraße“. Sonst zählt es nur, wenn du nichts anderes sagst. '
      'Für das Warnschild sag „Schild Ampel“.';

  // Signs that need no "Schild"
  static const pageBareTitle = 'Kreisverkehr, Zebrastreifen, Bahnübergang';
  static const pageBareSay = 'Kreisverkehr';
  static const pageBareAlso = ['Kreisel', 'Schild Kreisverkehr'];
  static const pageBareEffect =
      'Navi trägt das Schild an dieser Stelle ein und gibt 1 Punkt. Du sagst nur das Wort, sonst nichts. '
      'In einem Satz („da ist ein Kreisverkehr“) passiert nichts.';

  // Signs on the map
  static String signNowSemantics(String name) => '$name gilt gerade.';
  static String signMapSemantics(String name, String dist) => 'Schild auf der Karte: $name, $dist voraus.';
  static String signMapBehindSemantics(String name) => 'Schild auf der Karte: $name, schon passiert.';

  // Page "Sprachbefehle"
  static const pageModeTitle = 'Spielemodus an/aus';
  static const pageModeSay = 'Spielemodus';
  static const pageModeAlso = ['Spielemodus an', 'Spielen'];
  static const pageModeEffect =
      'Navi zählt Punkte für Schilder, die du ansagst. Mit „Spielemodus aus“ ist alles wie vorher.';
  static const pageSignTitle = 'So sagst du ein Schild an';
  static const pageSignSay = 'Schild Vorfahrt';
  static const pageSignAlso = ['Verkehrsschild Vorfahrt', 'Vorfahrtsschild'];
  static const pageSignEffect =
      'Sag zuerst „Schild“ oder „Verkehrsschild“, mach eine kurze Pause und sag dann den Namen. '
      'Navi merkt sich das Schild an dieser Stelle und gibt 1 Punkt.';
  static const pageSavedEffect = 'Navi merkt sich das Schild an dieser Stelle und gibt 1 Punkt.';
  static const pageRemoveTitle = 'Schild löschen';
  static const pageRemoveSay = 'Korrektur Schild Vorfahrt löschen';
  static const pageRemoveAlso = ['Schild Vorfahrt weg', 'Vorfahrtsschild löschen'];
  static const pageRemoveEffect = 'Navi löscht das nächste passende Schild in deiner Nähe und gibt 1 Punkt.';
  static const pageMovedTitle = 'Spielschild schon vorbei?';
  static const pageMovedSay = 'Schild Stopp minus 100 Meter';
  static const pageMovedAlso = ['Stoppschild minus 100 Meter'];
  static const pageMovedEffect =
      'Navi setzt das Schild so viele Meter früher, wie du sagst. Bis 500 Meter. Das geht bei jedem Schild. '
      'Sagst du es noch einmal, gilt die letzte Zahl.';
  static const pageTrucksSay = 'Schild Überholverbot Lkw';
  static const pageTrucksAlso = ['Verkehrsschild Überholverbot Lkw', 'Lkw Überholverbotsschild'];
  static const pageDigitalSay = 'Digitale Anzeige';
  static const pageDigitalAlso = ['Digitale Anzeige Schild'];
  static const pageDigitalEffect =
      'Geht auch ohne das Wort „Schild“. Navi merkt sich nur den Ort, nie einen Wert, und gibt 1 Punkt.';
  static const tips = [
    'Spielemodus: Das Mikrofon muss an sein.',
    'Ohne „Schild“ vorweg passiert nichts. Nur diese gehen ohne: Ampel, Kreisverkehr, Zebrastreifen, '
        'Bahnübergang und Digitale Anzeige. So löst Schimpfen im Auto nichts aus.',
    'Zwei Schilder an einer Stelle: „Ampel, Vorfahrtsstraße“.',
    '„Ampel“ ist die Ampel selbst. „Schild Ampel“ ist das Warnschild „Achtung, gleich kommt eine Ampel“.',
    'Schild schon vorbei? Sag „minus“, die Zahl und „Meter“ gleich nach dem Schild.',
  ];

  // Names of the signs
  static const noOvertakingTrucks = 'Überholverbot für Lkw';
  static const noOvertakingTrucksSaid = 'Überholverbot Lkw';
  static const noOvertakingTrucksRead = 'Überholverbot für Lastwagen';
  static const noOvertakingTrucksEnd = 'Ende Überholverbot Lkw';
  static const noOvertakingTrucksEndRead = 'Ende des Überholverbots für Lastwagen';
  static const digitalSign = 'Digitale Anzeige';
  static const digitalSignSaid = 'Anzeigetafel';
  static const digitalSignRead = 'Digitale Anzeige auf der Autobahn';
  static const priorityRoad = 'Vorfahrtsstraße';
  static const priorityRoadEnd = 'Ende Vorfahrtsstraße';
  static const priorityRoadEndRead = 'Ende der Vorfahrtsstraße';
  static const priority = 'Vorfahrt';
  static const giveWay = 'Vorfahrt gewähren';
  static const stop = 'Stopp';
  static const rightBeforeLeft = 'Rechts vor links';
  static const trafficLight = 'Ampel voraus';
  static const trafficLightRead = 'Warnschild: gleich kommt eine Ampel';
  static const trafficLightSaid = 'Ampelwarnung';
  static const trafficLightHere = 'Ampel';
  static const trafficLightHereRead = 'Ampel an dieser Stelle';

  // Names that are a command themselves are never said alone.
  static const _entered = ' eingetragen';
  static const trafficLightHereSaid = 'Ampel$_entered';
  static const roundaboutSaid = 'Kreisverkehr$_entered';
  static const zebraSaid = 'Zebrastreifen$_entered';
  static const railCrossingSaid = 'Bahnübergang$_entered';
  static const lightRemovedSpoken = 'Entfernt';
  static String lightRemoved(String name) => '$name entfernt';
  static const roundabout = 'Kreisverkehr';
  static const zebra = 'Zebrastreifen';
  static const noOvertaking = 'Überholverbot';
  static const noOvertakingEnd = 'Ende Überholverbot';
  static const noOvertakingEndRead = 'Ende des Überholverbots';
  static const oneWay = 'Einbahnstraße';
  static const noEntry = 'Einfahrt verboten';
  static const children = 'Kinder';
  static const childrenRead = 'Achtung Kinder';
  static const wildlife = 'Wildwechsel';
  static const railCrossing = 'Bahnübergang';
  static const curve = 'Kurve';
  static const slippery = 'Glätte';
  static const uphill = 'Steigung';
  static const downhill = 'Gefälle';
  static const motorway = 'Autobahn';
  static const motorwayEnd = 'Ende Autobahn';
  static const motorwayEndRead = 'Ende der Autobahn';
  static const motorRoad = 'Kraftfahrstraße';
  static const motorRoadEnd = 'Ende Kraftfahrstraße';
  static const motorRoadEndRead = 'Ende der Kraftfahrstraße';
  static const calmZone = 'Verkehrsberuhigter Bereich';
  static const calmZoneEnd = 'Ende verkehrsberuhigt';
  static const calmZoneEndRead = 'Ende des verkehrsberuhigten Bereichs';
  static const zone30 = 'Dreißigerzone';
  static const zone30Read = 'Tempo-30-Zone';
  static const zone30End = 'Ende Dreißigerzone';
  static const zone30EndRead = 'Ende der Tempo-30-Zone';
  static const parking = 'Parkplatz';
  static const fuel = 'Tankstelle';
}
