import '../models.dart';

/// How far past a manoeuvre the car must be before the limit ends (m): GPS
/// noise at a junction does not end it.
const turnMargin = 15.0;

/// Does passing this manoeuvre end an own speed limit? Yes for leaving the
/// road: a turn, a motorway exit or ramp, joining a motorway, a roundabout, a
/// U-turn. No for a bend, a change of the road's name, going straight, a slight
/// turn or a fork on the same road, arriving.
bool endsLimit(Maneuver m) {
  final slight = m.modifier == 'slight left' || m.modifier == 'slight right' || m.modifier == 'straight';
  return switch (m.type) {
    'off ramp' || 'on ramp' || 'merge' => true,
    'roundabout' || 'rotary' || 'roundabout turn' || 'exit roundabout' || 'exit rotary' => true,
    'turn' || 'end of road' => !slight,
    'fork' => false,
    _ => false,
  };
}

/// The first step after [since] metres on the route that ends the limit and
/// that the car at [along] has passed by [turnMargin]; null if none. Steps
/// are in route order; the first one is the start and never counts.
RouteStep? passedTurn(List<RouteStep> steps, double since, double along) {
  for (var i = 1; i < steps.length; i++) {
    final s = steps[i];
    if (s.alongRoute <= since) continue;
    if (along < s.alongRoute + turnMargin) return null;
    if (endsLimit(s.maneuver)) return s;
  }
  return null;
}
