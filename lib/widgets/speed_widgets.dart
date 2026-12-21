import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'app_theme.dart';
import 'breathe.dart';
import 'palette.dart';

/// Speed limit sign: round, white, red ring. Only the number, like the real sign.
class SpeedLimitSign extends StatelessWidget {
  final int kmh;
  final double size;

  /// The own limit needs a look: the ring turns amber and breathes.
  final bool blinking;

  const SpeedLimitSign({super.key, required this.kmh, this.size = 64, this.blinking = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${Texts.speedLimitLabel}: $kmh',
      excludeSemantics: true,
      child: Breathe(active: blinking, low: 0.5, child: Material(
        elevation: 4,
        shape: const CircleBorder(),
        color: Colors.white,
        child: Container(
          width: size,
          height: size,
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: blinking ? warnAmber : hazardRed, width: 7),
          ),
          child: FittedBox(
            child: Text('$kmh',
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: ink)),
          ),
        ),
      )),
    );
  }
}

/// The own speed: a dark rectangle, never round, so it is not mistaken for a
/// sign. It turns amber and blinks while the speed is above the limit, because
/// the limit from the map is not always up to date and the driver should look
/// at the real signs.
class SpeedBox extends StatelessWidget {
  final double speed;
  final bool over;

  const SpeedBox({super.key, required this.speed, this.over = false});

  @override
  Widget build(BuildContext context) {
    final kmh = (speed * 3.6).round();
    final text = over ? ink : Colors.white;
    return Semantics(
      label: '${Texts.speedOwnLabel}: $kmh',
      excludeSemantics: true,
      child: Breathe(active: over, low: 0.5, child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(10),
        color: over ? warnAmber : ink,
        child: Container(
          width: 76,
          height: 56,
          // On the dark bar the dark box would vanish.
          foregroundDecoration: context.isDark && !over
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: darkOutline, width: 1.5))
              : null,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$kmh',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: text)),
                Text('km/h',
                    style: TextStyle(fontSize: 12, color: over ? ink : const Color(0xFFBDC1C6))),
              ],
            ),
          ),
        ),
      )),
    );
  }
}

/// Limit sign above the own speed; the sign fades in and out, the box stays.
/// While the own limit blinks, a tap on the sign keeps it ([onKeep]), like a
/// tap on the blinking sign in the row; on the motorway the row shows other
/// signs, so the map sign is the place to keep it.
class SpeedColumn extends StatelessWidget {
  final double speed;
  final int? limit;
  final bool over;
  final bool blinking;
  final String? keepLabel;
  final VoidCallback? onKeep;

  const SpeedColumn({
    super.key,
    required this.speed,
    required this.limit,
    required this.over,
    this.blinking = false,
    this.keepLabel,
    this.onKeep,
  });

  Widget _sign(int kmh) {
    final sign = SpeedLimitSign(kmh: kmh, blinking: blinking);
    if (!blinking || onKeep == null) return sign;
    return Semantics(
      button: true,
      label: keepLabel,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onKeep, child: sign),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: limit == null
              ? const SizedBox.shrink(key: ValueKey('none'))
              : Padding(
                  key: ValueKey(limit),
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _sign(limit!),
                ),
        ),
        SpeedBox(speed: speed, over: over),
      ],
    );
  }
}
