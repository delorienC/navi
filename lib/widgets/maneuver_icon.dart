import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/instructions.dart';
import 'roundabout_symbol.dart';

/// The sign of a manoeuvre; without one (drive on) an arrow straight ahead.
/// It always points where the text of the instruction says.
class ManeuverIcon extends StatelessWidget {
  final Maneuver? maneuver;
  final double? size;
  final Color? color;
  const ManeuverIcon(this.maneuver, {super.key, this.size, this.color});

  @override
  Widget build(BuildContext context) {
    final m = maneuver, name = m == null ? 'straight' : iconNameFor(m);
    if (name != 'roundabout') return Icon(_icons[name] ?? Icons.straight, size: size, color: color);
    final theme = IconTheme.of(context);
    return RoundaboutSymbol(
      size: size ?? theme.size ?? 24,
      color: color ?? theme.color ?? Colors.black,
      angle: m!.exitAngle,
      exit: m.exit,
    );
  }
}

const _icons = {
  'flag': Icons.flag,
  'navigation': Icons.navigation,
  'fork_left': Icons.fork_left,
  'fork_right': Icons.fork_right,
  'ramp_left': Icons.ramp_left,
  'ramp_right': Icons.ramp_right,
  'u_turn': Icons.u_turn_left,
  'turn_sharp_right': Icons.turn_sharp_right,
  'turn_right': Icons.turn_right,
  'turn_slight_right': Icons.turn_slight_right,
  'turn_slight_left': Icons.turn_slight_left,
  'turn_left': Icons.turn_left,
  'turn_sharp_left': Icons.turn_sharp_left,
};
