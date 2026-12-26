import 'dart:math' as math;

import '../models.dart';

/// How far before a manoeuvre it is said, in metres: early, again, and now.
typedef AnnounceLead = ({double early, double again, double now});

/// The faster one drives, the earlier (wish of Dimitrios): time to understand
/// and to change the lane, and the way it takes to brake gently down to the
/// speed of the turn. Never later than at a slow drive.
AnnounceLead announceLead(TravelMode mode, double speed, Maneuver m) {
  final least = switch (mode) {
    TravelMode.car || TravelMode.motorbike => (early: 1500.0, again: 400.0, now: 60.0),
    TravelMode.bike => (early: 400.0, again: 120.0, now: 25.0),
    TravelMode.foot => (early: 200.0, again: 50.0, now: 12.0),
  };
  if (!mode.motor) return (early: least.early, again: least.again, now: math.max(least.now, speed * 6));
  final slow = math.min(speed, _speedAt(m));
  final braking = (speed * speed - slow * slow) / (2 * _gently);
  final again = [least.again, speed * 20, speed * 10 + braking].reduce(math.max);
  return (
    early: [least.early, speed * 60, again * 2].reduce(math.max),
    again: again,
    now: math.max(least.now, speed * 6),
  );
}

/// Braking without a jolt, in m/s2.
const _gently = 1.5;

/// About how fast a manoeuvre is driven, in m/s.
double _speedAt(Maneuver m) => switch (m.type) {
      'merge' || 'fork' || 'new name' => double.infinity,
      'off ramp' || 'on ramp' => 80 / 3.6,
      'arrive' => 0,
      'roundabout' || 'rotary' || 'roundabout turn' => 30 / 3.6,
      _ => switch (m.modifier) {
          'straight' => double.infinity,
          'slight left' || 'slight right' => 50 / 3.6,
          'uturn' => 5 / 3.6,
          _ => 20 / 3.6,
        },
    };
