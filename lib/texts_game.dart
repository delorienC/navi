/// Texts of the game mode. No spoken text may hold the word "Schild",
/// "Spielemodus" or "Korrektur": the microphone could take it for a command.
class GameTexts {
  static const sign = 'Schild';
  static const and = ' und ';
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
  static const already = 'Schon gespeichert';
  static String removed(String name) => 'Altes Schild „$name“ gelöscht';
  static String nothingToRemove(String name) => 'Nichts Altes hier: $name';
  static const noOldSign = 'Kein altes Schild hier. Eben Gesagtes: „Zurück“';
  static String nothingHere(String name) => 'Hier ist nichts eingetragen: $name';
  static const noPosition = 'Noch keine Position';

  // Where an entry said with "minus" lies (the board beside the map).
  static String behindBoardDetail(String name, int meters) => '$name, $meters Meter hinter dir';
  static String behindShown(int m) => '$m m hinter dir';
  static String behindSemantics(int m) => '$m Meter hinter dir';
  static const undoneBanner = 'Zurückgenommen, 1 Punkt weniger';
  static const tooFarBanner = 'Mehr als 500 Meter geht nicht';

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
  static String signMapSemantics(String name, String dist) => 'Schild auf der Karte: $name, $dist voraus.';

  /// A warning the car has passed, and a sign the camera reads right now.
  static String signHoldsSemantics(String name) => 'Schild: $name, gilt hier.';
  static String signComesSemantics(String name) => 'Schild voraus: $name.';
  static String signMapBehindSemantics(String name) => 'Schild auf der Karte: $name, schon passiert.';

  // Page "Sprachbefehle"
  static const pageModeTitle = 'Spielemodus an/aus';
  static const pageModeSay = 'Spielemodus';
  static const pageModeAlso = ['Spielemodus an', 'Spielen'];
  static const pageModeEffect =
      'Navi zählt Punkte für Schilder, die du ansagst. Mit „Spielemodus aus“ ist alles wie vorher.';
  static const pageSignTitle = 'So sagst du ein Schild an';
  static const pageSignSay = 'Vorfahrt achten';
  static const pageSignAlso = ['Schild Vorfahrt achten'];
  static const pageSignEffect =
      'Sag nur den Namen, sonst nichts. „Schild“ davor ist nicht nötig. '
      'Navi setzt das Schild kurz vor die nächste Kreuzung auf deinem Weg und gibt 1 Punkt. '
      'Kennt es keine in der Nähe, bleibt das Schild, wo du es sagst.';
  static const pageSavedEffect = 'Navi merkt sich das Schild an dieser Stelle und gibt 1 Punkt.';
  static const pageRemoveTitle = 'Schild löschen';
  static const pageRemoveSay = 'Korrektur Vorfahrt achten löschen';
  static const pageRemoveAlso = ['Vorfahrt achten weg', 'Schild Vorfahrt achten löschen'];
  static const pageRemoveEffect =
      'Navi löscht das alte passende Schild, an dem du gerade bist oder eben vorbeigefahren bist, '
      'und gibt 1 Punkt. Eben Gesagtes nimmst du mit „Zurück“ weg.';
  static const pageRemoveLastTitle = 'Letztes Schild löschen';
  static const pageRemoveLastSay = 'Schild löschen';
  static const pageRemoveLastEffect = 'Navi löscht das alte Schild, an dem du zuletzt vorbeigefahren bist.';
  static const pageAbsentTitle = 'Schild gibt es nicht';
  static const pageAbsentSay = 'Ampel gibt es nicht';
  static const pageAbsentAlso = ['keine Ampel', 'Ampel gibt es hier nicht'];
  static const pageAbsentEffect =
      'Navi blendet das Schild an dieser Stelle dauerhaft aus, auch dein eigenes. Mit „Zurück“ holst du es wieder.';
  static const pageMovedTitle = 'Spielschild schon vorbei?';
  static const pageMovedSay = 'Stopp minus 100 Meter';
  static const pageMovedAlso = ['Stoppschild minus 100 Meter'];
  static const pageMovedEffect =
      'Navi setzt das Schild so viele Meter früher, wie du sagst. Bis 500 Meter. Das geht bei jedem Schild. '
      'Sagst du es noch einmal, gilt die letzte Zahl. '
      'Mit „minus“ liegt das Schild hinter dir, ohne „minus“ voraus.';
  static const pageTrucksSay = 'Überholverbot Lkw';
  static const pageTrucksAlso = ['Überholverbot für Lkw', 'Schild Überholverbot Lkw'];
  static const pageDigitalSay = 'Digitale Anzeige';
  static const pageDigitalAlso = ['Digitale Anzeige Schild'];
  static const pageDigitalEffect =
      'Geht auch ohne das Wort „Schild“. Navi merkt sich nur den Ort, nie einen Wert, und gibt 1 Punkt.';
  static const tips = [
    'Spielemodus: Das Mikrofon muss an sein.',
    'Sag nur den Namen und sonst nichts. In einem Satz („da ist eine Ampel“) passiert nichts.',
    'Zwei Schilder an einer Stelle: „Ampel, Vorfahrtsstraße“.',
    '„Ampel“ ist die Ampel selbst. „Schild Ampel“ ist das Warnschild „Achtung, gleich kommt eine Ampel“.',
    'Schild schon vorbei? Sag gleich danach „minus“ und die Meter, zum Beispiel „minus 200“. Das Wort „Meter“ darfst du weglassen.',
    '„Vorfahrt achten“ und „Vorfahrtsstraße“ setzt Navi vor die nächste Kreuzung. '
        'Sagst du „minus“ und eine Zahl, gilt genau deine Angabe.',
  ];

  // Names of the signs
  static const noOvertakingTrucks = 'Überholverbot für Lkw';
  static const noOvertakingTrucksRead = 'Überholverbot für Lastwagen';
  static const noOvertakingTrucksEnd = 'Ende Überholverbot Lkw';
  static const noOvertakingTrucksEndRead = 'Ende des Überholverbots für Lastwagen';
  static const digitalSign = 'Digitale Anzeige';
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
