import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/instructions.dart';

/// Symbol für ein Fahrmanöver.
IconData maneuverIcon(Maneuver m) => switch (iconNameFor(m)) {
      'flag' => Icons.flag,
      'navigation' => Icons.navigation,
      'roundabout' => Icons.roundabout_right,
      'merge' => Icons.merge,
      'fork_left' => Icons.fork_left,
      'fork_right' => Icons.fork_right,
      'ramp_left' => Icons.ramp_left,
      'ramp_right' => Icons.ramp_right,
      'u_turn' => Icons.u_turn_left,
      'turn_sharp_right' => Icons.turn_sharp_right,
      'turn_right' => Icons.turn_right,
      'turn_slight_right' => Icons.turn_slight_right,
      'turn_slight_left' => Icons.turn_slight_left,
      'turn_left' => Icons.turn_left,
      'turn_sharp_left' => Icons.turn_sharp_left,
      _ => Icons.straight,
    };
