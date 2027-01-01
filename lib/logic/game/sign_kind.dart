// ignore_for_file: prefer_initializing_formals
import '../../texts_game.dart';
import '../../texts_signs.dart';

/// Every road sign the game knows: this is the only list. A new sign is one
/// entry here and its name in [GameTexts]; the recognition, the storage and
/// the views take it from here.
///
/// [words] are the spoken names without the word "Schild", in lower case. The
/// recognition also finds them in compounds ("Stoppschild", "Kurvenschild").
enum SignKind {
  priorityRoad(GameTexts.priorityRoad, ['vorfahrtsstraße', 'vorfahrtstraße', 'hauptstraße']),
  priorityRoadEnd(GameTexts.priorityRoadEnd, [
    'ende vorfahrtsstraße',
    'vorfahrtsstraße ende',
  ], spoken: GameTexts.priorityRoadEndRead),
  priority(GameTexts.priority, ['vorfahrt']),
  giveWay(GameTexts.giveWay, ['vorfahrt gewähren', 'vorfahrt achten', 'vorfahrt beachten']),
  stop(GameTexts.stop, ['stopp', 'stop']),
  rightBeforeLeft(GameTexts.rightBeforeLeft, ['rechts vor links']),

  /// The warning "lights ahead": "Schild Ampel".
  trafficLight(GameTexts.trafficLight, ['ampelwarnung'], spoken: GameTexts.trafficLightRead),

  /// The lights themselves: "Ampel" alone.
  trafficLightHere(GameTexts.trafficLightHere, ['ampel'], spoken: GameTexts.trafficLightHereRead, bare: true),
  roundabout(GameTexts.roundabout, ['kreisverkehr', 'kreisel'], bare: true),
  zebra(GameTexts.zebra, ['zebrastreifen', 'fußgängerüberweg'], bare: true),
  noOvertaking(GameTexts.noOvertaking, ['überholverbot']),
  noOvertakingEnd(GameTexts.noOvertakingEnd, [
    'ende überholverbot',
    'überholverbot ende',
  ], spoken: GameTexts.noOvertakingEndRead),

  /// Sign 282: lifts the speed limit and the ban on overtaking.
  allEnd(SignNames.allEnd, [
    'ende aller streckenverbote',
    'ende aller verbote',
    'alle streckenverbote ende',
    'alle verbote ende',
    'alles ende',
  ]),
  oneWay(GameTexts.oneWay, ['einbahnstraße', 'einbahn']),
  noEntry(GameTexts.noEntry, ['einfahrt verboten', 'durchfahrt verboten']),
  children(GameTexts.children, ['kinder', 'achtung kinder'], spoken: GameTexts.childrenRead),
  wildlife(GameTexts.wildlife, ['wildwechsel', 'wild wechsel', 'wild', 'wildgefahr']),
  railCrossing(GameTexts.railCrossing, ['bahnübergang'], bare: true),
  curve(GameTexts.curve, ['kurve']),
  slippery(GameTexts.slippery, ['glätte']),
  uphill(GameTexts.uphill, ['steigung']),
  downhill(GameTexts.downhill, ['gefälle']),
  motorway(GameTexts.motorway, ['autobahn']),
  motorwayEnd(GameTexts.motorwayEnd, ['ende autobahn', 'autobahn ende'], spoken: GameTexts.motorwayEndRead),
  motorRoad(GameTexts.motorRoad, ['kraftfahrstraße', 'kraftfahrtstraße']),
  motorRoadEnd(GameTexts.motorRoadEnd, [
    'ende kraftfahrstraße',
    'kraftfahrstraße ende',
  ], spoken: GameTexts.motorRoadEndRead),
  calmZone(GameTexts.calmZone, ['verkehrsberuhigter bereich', 'spielstraße']),
  calmZoneEnd(GameTexts.calmZoneEnd, [
    'ende verkehrsberuhigter bereich',
    'verkehrsberuhigter bereich ende',
    'ende spielstraße',
  ], spoken: GameTexts.calmZoneEndRead),
  zone30(GameTexts.zone30, [
    'zone 30',
    'tempo 30 zone',
    '30 zone',
    'dreißiger zone',
    'dreißigerzone',
  ], spoken: GameTexts.zone30Read),
  zone30End(GameTexts.zone30End, [
    'ende zone 30',
    'zone 30 ende',
    'ende tempo 30 zone',
    'tempo 30 zone ende',
    'ende dreißigerzone',
  ], spoken: GameTexts.zone30EndRead),
  parking(GameTexts.parking, ['parkplatz']),
  fuel(GameTexts.fuel, ['tankstelle']),
  noOvertakingTrucks(GameTexts.noOvertakingTrucks, [
    'überholverbot lkw',
    'überholverbot für lkw',
    'lkw überholverbot',
    'überholverbot lastwagen',
    'überholverbot für lastwagen',
    'lastwagen überholverbot',
  ], spoken: GameTexts.noOvertakingTrucksRead),
  noOvertakingTrucksEnd(GameTexts.noOvertakingTrucksEnd, [
    'ende überholverbot lkw',
    'ende überholverbot für lkw',
    'ende lkw überholverbot',
    'überholverbot lkw ende',
    'überholverbot für lkw ende',
    'überholverbot für lastwagen ende',
    'lkw überholverbot ende',
    'ende überholverbot lastwagen',
    'ende lastwagen überholverbot',
  ], spoken: GameTexts.noOvertakingTrucksEndRead),

  // Seen often; "Schild Stau" is the warning, "Stau" alone the jam.
  skid(SignNames.skid, ['rutschgefahr', 'schleudergefahr', 'schleuder oder rutschgefahr']),
  danger(SignNames.danger, ['gefahrstelle', 'gefahrenstelle', 'achtung gefahr']),
  rockfall(SignNames.rockfall, ['steinschlag']),
  oncoming(SignNames.oncoming, ['gegenverkehr']),
  pedestrians(SignNames.pedestrians, ['fußgänger', 'achtung fußgänger'], spoken: SignNames.pedestriansRead),
  narrow(SignNames.narrow, [
    'engstelle',
    'verengte fahrbahn',
    'fahrbahnverengung',
    'fahrbahn verengt',
    'straßenverengung',
  ]),
  narrowRight(SignNames.narrowRight, [
    'engstelle rechts',
    'fahrbahnverengung rechts',
    'straßenverengung rechts',
    'rechts verengte fahrbahn',
    'verengte fahrbahn rechts',
    'einseitig rechts verengte fahrbahn',
  ]),
  narrowLeft(SignNames.narrowLeft, [
    'engstelle links',
    'fahrbahnverengung links',
    'straßenverengung links',
    'links verengte fahrbahn',
    'verengte fahrbahn links',
    'einseitig links verengte fahrbahn',
  ]),
  curveRight(SignNames.curveRight, ['kurve rechts', 'rechtskurve']),
  curveLeft(SignNames.curveLeft, ['kurve links', 'linkskurve']),
  doubleCurveRight(SignNames.doubleCurveRight, [
    'doppelkurve rechts',
    'doppelkurve',
    'doppelkurve zunächst rechts',
  ], spoken: SignNames.doubleCurveRightRead),
  doubleCurveLeft(SignNames.doubleCurveLeft, [
    'doppelkurve links',
    'doppelkurve zunächst links',
  ], spoken: SignNames.doubleCurveLeftRead),
  jamDanger(SignNames.jamDanger, ['staugefahr', 'stauende', 'stauwarnung']),
  unevenRoad(SignNames.unevenRoad, [
    'unebene fahrbahn',
    'unebenheit',
    'unebenheiten',
    'bodenwelle',
    'bodenwellen',
    'spurrillen',
    'spurrille',
    'spurrinnen',
  ]),
  chippings(SignNames.chippings, ['splitt', 'schotter', 'splitt schotter']),
  noUTurn(SignNames.noUTurn, ['wenden verboten', 'wendeverbot', 'verbot des wendens']),
  greenArrow(SignNames.greenArrow, ['grünpfeil', 'grüner pfeil']),
  plateLeft(SignNames.plateLeft, [
    'pfeil links',
    'pfeil nach links',
    'richtung links',
  ], spoken: SignNames.plateLeftRead),
  plateRight(SignNames.plateRight, [
    'pfeil rechts',
    'pfeil nach rechts',
    'richtung rechts',
  ], spoken: SignNames.plateRightRead),
  plateDangerLeft(SignNames.plateDangerLeft, [
    'gefahr links',
    'gefahrstelle links',
    'gefahrenstelle links',
  ], spoken: SignNames.plateDangerLeftRead),
  plateDangerRight(SignNames.plateDangerRight, [
    'gefahr rechts',
    'gefahrstelle rechts',
    'gefahrenstelle rechts',
  ], spoken: SignNames.plateDangerRightRead),
  plateChippings(SignNames.plateChippings, ['rollsplitt'], spoken: SignNames.plateChippingsRead),
  parkingDisc(SignNames.parkingDisc, ['parkscheibe']),
  parkingDisc2h(SignNames.parkingDisc2h, ['parkscheibe 2 stunden', 'parkscheibe zwei stunden', 'parkscheibe 2 std']),

  /// The gantry over the motorway; only its place is noted, never a value.
  digitalSign(
    GameTexts.digitalSign,
    ['digitale anzeige', 'digital anzeige'],
    spoken: GameTexts.digitalSignRead,
    bare: true,
  );

  const SignKind(this.label, this.words, {String? spoken, this.bare = false}) : _spoken = spoken;

  /// Name shown.
  final String label;
  final List<String> words;
  final String? _spoken;

  /// Named by its own word in the banners, never with "Schild".
  final bool bare;

  /// Stands at one place and cannot hold for a stretch: "Stopp 100 Meter" is
  /// how far ahead it is, as the plate below the sign says.
  bool get atOnePlace => const {
    giveWay,
    stop,
    trafficLight,
    trafficLightHere,
    roundabout,
    zebra,
    railCrossing,
    parking,
    fuel,
    greenArrow,
  }.contains(this);

  /// Tells of the next stretch: it still matters when the sign is passed.
  bool get warns => const {
    priorityRoad,
    trafficLight,
    zebra,
    railCrossing,
    children,
    wildlife,
    curve,
    slippery,
    uphill,
    downhill,
    skid,
    danger,
    rockfall,
    oncoming,
    pedestrians,
    narrow,
    narrowRight,
    narrowLeft,
    curveRight,
    curveLeft,
    doubleCurveRight,
    doubleCurveLeft,
    jamDanger,
    unevenRoad,
    chippings,
  }.contains(this);

  /// How long it stays in the list behind its place, null for not at all.
  SignStay? get stays => switch (this) {
    curve || curveRight || curveLeft || doubleCurveRight || doubleCurveLeft => SignStay.bend,
    priority || priorityRoad || giveWay || stop => SignStay.junction,
    trafficLight || zebra || railCrossing => SignStay.place,
    noOvertaking => SignStay.ban,
    _ => warns ? SignStay.stretch : null,
  };

  /// What ends here.
  Set<SignKind> get ends => switch (this) {
    allEnd => const {noOvertaking, noOvertakingTrucks},
    priorityRoadEnd => const {priorityRoad},
    noOvertakingEnd => const {noOvertaking},
    noOvertakingTrucksEnd => const {noOvertakingTrucks},
    _ => const {},
  };

  /// Name for screen readers.
  String get semantics => _spoken ?? label;
}

/// How long a sign without a length is shown behind its place.
enum SignStay {
  /// For a while: nothing tells where it ends.
  stretch,

  /// Until the bend is driven.
  bend,

  /// Until the car is past the next junction.
  junction,

  /// Until the car is at what it tells of.
  place,

  /// Until its end sign, or a turn.
  ban,
}
