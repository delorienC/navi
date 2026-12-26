import 'package:material_ui/material_ui.dart';

import 'curve_symbol.dart';
import 'led_blink.dart';
import 'led_digits.dart';

/// The three lamps of the LED housing: too fast, curve, hazard.
/// Symbols only (the screen reader gets the text from the display); off they
/// stay faintly visible; compact they are small dots.
class LedLamps extends StatelessWidget {
  final bool compact;
  final bool tooFast;

  /// Too fast by a lot: the lamp blinks like the digits.
  final bool tooFastBlink;
  final bool curve;

  /// Full braking: the hazard lamp blinks.
  final bool hazard;

  const LedLamps({
    super.key,
    required this.compact,
    required this.tooFast,
    required this.tooFastBlink,
    required this.curve,
    required this.hazard,
    this.size = 18,
    this.axis = Axis.vertical,
  });

  /// Symbol size, or the dot size when [compact].
  final double size;
  final Axis axis;

  @override
  Widget build(BuildContext context) {
    final lamps = [
      _Lamp(Icons.speed, LedMath.red, tooFast, tooFastBlink, compact, size),
      _Lamp(null, LedMath.amber, curve, false, compact, size),
      _Lamp(Icons.warning_amber_rounded, LedMath.red, hazard, hazard, compact, size),
    ];
    return Flex(direction: axis, mainAxisSize: MainAxisSize.min, children: lamps);
  }
}

class _Lamp extends StatelessWidget {
  final IconData? icon; // null: the curve
  final Color color;
  final bool on;
  final bool blink;
  final bool compact;
  final double size;

  const _Lamp(this.icon, this.color, this.on, this.blink, this.compact, this.size);

  @override
  Widget build(BuildContext context) {
    return LedBlink(
      active: on && blink,
      builder: (_, a) {
        final c = color.withValues(alpha: on ? a : LedMath.unlit);
        // Lamps sit 4 dp apart (6 dp side by side), specs by Susi.
        return Padding(
          padding: EdgeInsets.all(compact ? 1 : (size >= 32 ? 3 : 2)),
          child: compact
              ? Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: c),
                )
              : icon == null
                  ? CurveSymbol(size: size, color: c)
                  : Icon(icon, size: size, color: c),
        );
      },
    );
  }
}
