import 'dart:math' as math;

import '../models.dart';

/// Erzeugt deutsche Fahranweisungen aus OSRM-Manövern.
String _direction(String? modifier) => switch (modifier) {
      'uturn' => 'wenden',
      'sharp right' => 'scharf rechts abbiegen',
      'right' => 'rechts abbiegen',
      'slight right' => 'leicht rechts abbiegen',
      'straight' => 'geradeaus weiter',
      'slight left' => 'leicht links abbiegen',
      'left' => 'links abbiegen',
      'sharp left' => 'scharf links abbiegen',
      _ => 'weiter',
    };

String _side(String? modifier) {
  if (modifier == null) return '';
  if (modifier.contains('right')) return 'rechts';
  if (modifier.contains('left')) return 'links';
  return '';
}

/// "Dann" with a small sign: only for what comes at once, and only if there is
/// something to do; an arrow straight ahead would say nothing (Susi).
bool showsThen(RouteStep? step, RouteStep? after, {required bool quiet, double speed = 0}) =>
    step != null &&
    after != null &&
    !quiet &&
    after.alongRoute - step.alongRoute < math.max(200, speed * 8) &&
    iconNameFor(after.maneuver) != 'straight';

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

String _ordinal(int n) => const {
      1: 'erste',
      2: 'zweite',
      3: 'dritte',
      4: 'vierte',
      5: 'fünfte',
      6: 'sechste',
      7: 'siebte',
      8: 'achte',
    }[n] ??
    '$n.';

/// Anweisung ohne Entfernung, z. B. "Rechts abbiegen auf Hauptstraße".
String instructionFor(RouteStep step, {TravelMode mode = TravelMode.car}) {
  final m = step.maneuver;
  final road = step.roadName;
  final onRoad = road.isNotEmpty ? ' auf $road' : '';
  final side = _side(m.modifier);
  final toward = (step.destinations != null && step.destinations!.isNotEmpty)
      ? ' Richtung ${step.destinations}'
      : '';

  switch (m.type) {
    case 'depart':
      final verb = mode == TravelMode.foot ? 'Gehen' : (mode == TravelMode.bike ? 'Fahren' : 'Fahren');
      return road.isNotEmpty ? '$verb Sie los auf $road' : '$verb Sie los';
    case 'arrive':
      if (side.isNotEmpty) return 'Ziel erreicht, es befindet sich $side';
      return 'Ziel erreicht';
    case 'turn':
    case 'end of road':
      final prefix = m.type == 'end of road' ? 'Am Ende der Straße ' : '';
      final dir = _direction(m.modifier);
      return prefix.isEmpty ? '${_cap(dir)}$onRoad' : '$prefix$dir$onRoad';
    case 'new name':
      return road.isNotEmpty ? 'Weiter auf $road' : 'Geradeaus weiter';
    case 'continue':
      if (m.modifier == 'uturn') return 'Wenden$onRoad';
      if (m.modifier == null || m.modifier == 'straight') {
        return road.isNotEmpty ? 'Geradeaus weiter auf $road' : 'Geradeaus weiter';
      }
      return '${_cap(_direction(m.modifier))}$onRoad';
    case 'merge':
      return side.isNotEmpty ? 'Nach $side einfädeln$onRoad' : 'Einfädeln$onRoad';
    case 'on ramp':
      return side.isNotEmpty
          ? 'Auffahrt $side nehmen$onRoad$toward'
          : 'Auffahrt nehmen$onRoad$toward';
    case 'off ramp':
      return side.isNotEmpty
          ? 'Ausfahrt $side nehmen$toward$onRoad'
          : 'Ausfahrt nehmen$toward$onRoad';
    case 'fork':
      return side.isNotEmpty
          ? 'An der Gabelung $side halten$onRoad$toward'
          : 'An der Gabelung geradeaus$onRoad';
    case 'roundabout':
    case 'rotary':
      if (m.exit != null && m.exit! > 0) {
        return 'Im Kreisverkehr die ${_ordinal(m.exit!)} Ausfahrt nehmen$onRoad';
      }
      return 'In den Kreisverkehr einfahren$onRoad';
    case 'roundabout turn':
      return 'Am Kreisverkehr ${_direction(m.modifier)}$onRoad';
    case 'exit roundabout':
    case 'exit rotary':
      return 'Kreisverkehr verlassen$onRoad';
    case 'notification':
    default:
      if (m.modifier != null && m.modifier != 'straight') {
        return '${_cap(_direction(m.modifier))}$onRoad';
      }
      return road.isNotEmpty ? 'Weiter auf $road' : 'Geradeaus weiter';
  }
}

/// Text for the next manoeuvre on screen. Before the destination is reached it
/// must not say "Ziel erreicht" yet, so the last stretch only says to carry on.
String nextInstruction(RouteStep? step, {TravelMode mode = TravelMode.car}) =>
    step == null || step.maneuver.type == 'arrive'
        ? 'Der Route folgen'
        : instructionFor(step, mode: mode);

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
      return switch (side) { 'links' => 'turn_slight_left', 'rechts' => 'turn_slight_right', _ => 'straight' };
    case 'new name': // the text says "Weiter auf"
      return 'straight';
    case 'fork':
      return switch (side) { 'links' => 'fork_left', 'rechts' => 'fork_right', _ => 'straight' };
    case 'on ramp':
    case 'off ramp':
      return switch (side) { 'links' => 'ramp_left', 'rechts' => 'ramp_right', _ => 'straight' };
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
