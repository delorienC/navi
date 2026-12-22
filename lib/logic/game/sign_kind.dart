// ignore_for_file: prefer_initializing_formals
import '../../texts_game.dart';

/// Every road sign the game knows: this is the only list. A new sign is one
/// entry here and its name in [GameTexts]; the recognition, the storage and
/// the views take it from here.
///
/// [words] are the spoken names without the word "Schild", in lower case. The
/// recognition also finds them in compounds ("Stoppschild", "Kurvenschild").
enum SignKind {
  priorityRoad(GameTexts.priorityRoad, ['vorfahrtsstraße', 'vorfahrtstraße', 'hauptstraße']),
  priorityRoadEnd(GameTexts.priorityRoadEnd, ['ende vorfahrtsstraße', 'vorfahrtsstraße ende'], spoken: GameTexts.priorityRoadEndRead),
  priority(GameTexts.priority, ['vorfahrt']),
  giveWay(GameTexts.giveWay, ['vorfahrt gewähren', 'vorfahrt achten', 'vorfahrt beachten']),
  stop(GameTexts.stop, ['stopp', 'stop']),
  rightBeforeLeft(GameTexts.rightBeforeLeft, ['rechts vor links']),
  /// The warning "lights ahead": "Schild Ampel".
  trafficLight(GameTexts.trafficLight, ['ampelwarnung'], spoken: GameTexts.trafficLightRead, said: GameTexts.trafficLightSaid),

  /// The lights themselves: "Ampel" alone.
  trafficLightHere(GameTexts.trafficLightHere, ['ampel'],
      spoken: GameTexts.trafficLightHereRead, said: GameTexts.trafficLightHereSaid, bare: true),
  roundabout(GameTexts.roundabout, ['kreisverkehr', 'kreisel'], said: GameTexts.roundaboutSaid, bare: true),
  zebra(GameTexts.zebra, ['zebrastreifen', 'fußgängerüberweg'], said: GameTexts.zebraSaid, bare: true),
  noOvertaking(GameTexts.noOvertaking, ['überholverbot']),
  noOvertakingEnd(GameTexts.noOvertakingEnd, ['ende überholverbot', 'überholverbot ende'], spoken: GameTexts.noOvertakingEndRead),
  oneWay(GameTexts.oneWay, ['einbahnstraße', 'einbahn']),
  noEntry(GameTexts.noEntry, ['einfahrt verboten', 'durchfahrt verboten']),
  children(GameTexts.children, ['kinder', 'achtung kinder'], spoken: GameTexts.childrenRead),
  wildlife(GameTexts.wildlife, ['wildwechsel', 'wild wechsel', 'wild']),
  railCrossing(GameTexts.railCrossing, ['bahnübergang'], said: GameTexts.railCrossingSaid, bare: true),
  curve(GameTexts.curve, ['kurve']),
  slippery(GameTexts.slippery, ['glätte']),
  uphill(GameTexts.uphill, ['steigung']),
  downhill(GameTexts.downhill, ['gefälle']),
  motorway(GameTexts.motorway, ['autobahn']),
  motorwayEnd(GameTexts.motorwayEnd, ['ende autobahn', 'autobahn ende'], spoken: GameTexts.motorwayEndRead),
  motorRoad(GameTexts.motorRoad, ['kraftfahrstraße', 'kraftfahrtstraße']),
  motorRoadEnd(GameTexts.motorRoadEnd, ['ende kraftfahrstraße', 'kraftfahrstraße ende'], spoken: GameTexts.motorRoadEndRead),
  calmZone(GameTexts.calmZone, ['verkehrsberuhigter bereich', 'spielstraße']),
  calmZoneEnd(GameTexts.calmZoneEnd, ['ende verkehrsberuhigter bereich', 'verkehrsberuhigter bereich ende', 'ende spielstraße'], spoken: GameTexts.calmZoneEndRead),
  zone30(GameTexts.zone30, ['zone 30', 'tempo 30 zone', '30 zone', 'dreißiger zone', 'dreißigerzone'], spoken: GameTexts.zone30Read),
  zone30End(GameTexts.zone30End, ['ende zone 30', 'zone 30 ende', 'ende tempo 30 zone', 'tempo 30 zone ende', 'ende dreißigerzone'], spoken: GameTexts.zone30EndRead),
  parking(GameTexts.parking, ['parkplatz']),
  fuel(GameTexts.fuel, ['tankstelle']),
  noOvertakingTrucks(GameTexts.noOvertakingTrucks, [
    'überholverbot lkw', 'überholverbot für lkw', 'lkw überholverbot',
    'überholverbot lastwagen', 'überholverbot für lastwagen', 'lastwagen überholverbot',
  ], spoken: GameTexts.noOvertakingTrucksRead, said: GameTexts.noOvertakingTrucksSaid),
  noOvertakingTrucksEnd(GameTexts.noOvertakingTrucksEnd, [
    'ende überholverbot lkw', 'ende überholverbot für lkw', 'ende lkw überholverbot',
    'überholverbot lkw ende', 'lkw überholverbot ende', 'ende überholverbot lastwagen',
    'ende lastwagen überholverbot',
  ], spoken: GameTexts.noOvertakingTrucksEndRead),

  /// The gantry over the motorway; only its place is noted, never a value.
  digitalSign(GameTexts.digitalSign, ['digitale anzeige', 'digital anzeige'],
      spoken: GameTexts.digitalSignRead, said: GameTexts.digitalSignSaid, bare: true);

  const SignKind(this.label, this.words, {String? spoken, String? said, this.bare = false})
      : _spoken = spoken,
        _said = said;

  /// Name shown.
  final String label;
  final List<String> words;
  final String? _spoken;
  final String? _said;

  /// Counts without the word "Schild", too.
  final bool bare;

  /// Name as Navi says it: never one that is a command itself.
  String get said => _said ?? label;

  /// Name for screen readers.
  String get semantics => _spoken ?? label;
}
