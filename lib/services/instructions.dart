import 'dart:math' as math;

import '../models.dart';
import '../texts_guidance.dart';

/// Makes German driving instructions from OSRM manoeuvres.
String _direction(String? modifier) => switch (modifier) {
  'uturn' => GuidanceTexts.uTurn,
  'sharp right' => GuidanceTexts.sharpRight,
  'right' => GuidanceTexts.turnRight,
  'slight right' => GuidanceTexts.slightRight,
  'straight' => GuidanceTexts.straightOn,
  'slight left' => GuidanceTexts.slightLeft,
  'left' => GuidanceTexts.turnLeft,
  'sharp left' => GuidanceTexts.sharpLeft,
  _ => GuidanceTexts.carryOn,
};

String _side(String? modifier) {
  if (modifier == null) return '';
  if (modifier.contains('right')) return GuidanceTexts.right;
  if (modifier.contains('left')) return GuidanceTexts.left;
  return '';
}

/// "Dann" with a small sign: only for what comes at once, and only if there is
/// something to do; an arrow straight ahead would say nothing.
bool showsThen(RouteStep? step, RouteStep? after, {required bool quiet, double speed = 0}) =>
    step != null &&
    after != null &&
    !quiet &&
    after.alongRoute - step.alongRoute < math.max(200, speed * 8) &&
    iconNameFor(after.maneuver) != 'straight';

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// The instruction without a distance, such as "Rechts abbiegen auf Hauptstraße".
String instructionFor(RouteStep step, {TravelMode mode = TravelMode.car}) {
  final m = step.maneuver;
  final road = step.roadName;
  final onRoad = road.isNotEmpty ? GuidanceTexts.onRoad(road) : '';
  final side = _side(m.modifier);
  final toward = (step.destinations != null && step.destinations!.isNotEmpty)
      ? GuidanceTexts.toward(step.destinations!)
      : '';

  switch (m.type) {
    case 'depart':
      return GuidanceTexts.setOff(road, onFoot: mode == TravelMode.foot);
    case 'arrive':
      return side.isNotEmpty ? GuidanceTexts.arrivedAt(side) : GuidanceTexts.arrived;
    case 'turn':
    case 'end of road':
      final prefix = m.type == 'end of road' ? GuidanceTexts.endOfRoad : '';
      final dir = _direction(m.modifier);
      return prefix.isEmpty ? '${_cap(dir)}$onRoad' : '$prefix$dir$onRoad';
    case 'new name':
      return road.isNotEmpty ? GuidanceTexts.carryOnTo(road) : GuidanceTexts.goStraight;
    case 'continue':
      if (m.modifier == 'uturn') return GuidanceTexts.turnAround(onRoad);
      if (m.modifier == null || m.modifier == 'straight') {
        return road.isNotEmpty ? GuidanceTexts.goStraightOn(road) : GuidanceTexts.goStraight;
      }
      return '${_cap(_direction(m.modifier))}$onRoad';
    case 'merge':
      return GuidanceTexts.merge(side, onRoad);
    case 'on ramp':
      return GuidanceTexts.onRamp(side, onRoad, toward);
    case 'off ramp':
      return GuidanceTexts.offRamp(side, onRoad, toward);
    case 'fork':
      return GuidanceTexts.fork(side, onRoad, toward);
    case 'roundabout':
    case 'rotary':
      if (m.exit != null && m.exit! > 0) {
        return GuidanceTexts.roundaboutExit(GuidanceTexts.ordinal(m.exit!), onRoad);
      }
      return GuidanceTexts.enterRoundabout(onRoad);
    case 'roundabout turn':
      return GuidanceTexts.roundaboutTurn(_direction(m.modifier), onRoad);
    case 'exit roundabout':
    case 'exit rotary':
      return GuidanceTexts.leaveRoundabout(onRoad);
    case 'notification':
    default:
      if (m.modifier != null && m.modifier != 'straight') {
        return '${_cap(_direction(m.modifier))}$onRoad';
      }
      return road.isNotEmpty ? GuidanceTexts.carryOnTo(road) : GuidanceTexts.goStraight;
  }
}

/// Text for the next manoeuvre on screen. Before the destination is reached it
/// must not say "Ziel erreicht" yet, so the last stretch only says to carry on.
String nextInstruction(RouteStep? step, {TravelMode mode = TravelMode.car}) =>
    step == null || step.maneuver.type == 'arrive' ? GuidanceTexts.followRoute : instructionFor(step, mode: mode);

/// The sign for a manoeuvre. It points where [instructionFor] says; without a
/// side in the text it is an arrow straight ahead, never a guess.
String iconNameFor(Maneuver m) {
  final side = _side(m.modifier);
  switch (m.type) {
    case 'arrive':
      return 'flag';
    case 'depart':
      return 'navigation';
    case 'roundabout':
    case 'rotary':
    case 'roundabout turn':
    case 'exit roundabout':
    case 'exit rotary':
      return 'roundabout';
    case 'merge':
      return switch (side) {
        GuidanceTexts.left => 'turn_slight_left',
        GuidanceTexts.right => 'turn_slight_right',
        _ => 'straight',
      };
    case 'new name': // the text says "Weiter auf"
      return 'straight';
    case 'fork':
      return switch (side) {
        GuidanceTexts.left => 'fork_left',
        GuidanceTexts.right => 'fork_right',
        _ => 'straight',
      };
    case 'on ramp':
    case 'off ramp':
      return switch (side) {
        GuidanceTexts.left => 'ramp_left',
        GuidanceTexts.right => 'ramp_right',
        _ => 'straight',
      };
  }
  return switch (m.modifier) {
    'uturn' => 'u_turn',
    'sharp right' => 'turn_sharp_right',
    'right' => 'turn_right',
    'slight right' => 'turn_slight_right',
    'slight left' => 'turn_slight_left',
    'left' => 'turn_left',
    'sharp left' => 'turn_sharp_left',
    _ => 'straight',
  };
}
