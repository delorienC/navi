import 'package:material_ui/material_ui.dart';

import '../texts.dart';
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

/// The limit sign from the map at the right of the map, 64 dp (Susi). While
/// the own limit blinks, a tap on it keeps the own limit ([onKeep]), like a
/// tap on the blinking sign in the action bar. Without a limit nothing shows.
class MapLimitSign extends StatelessWidget {
  final int? limit;
  final bool blinking;
  final String? keepLabel;
  final VoidCallback? onKeep;

  const MapLimitSign({super.key, required this.limit, this.blinking = false, this.keepLabel, this.onKeep});

  @override
  Widget build(BuildContext context) {
    final lim = limit;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: lim == null
          ? const SizedBox.shrink(key: ValueKey('none'))
          : KeyedSubtree(key: ValueKey(lim), child: _sign(lim)),
    );
  }

  Widget _sign(int kmh) {
    final sign = SpeedLimitSign(kmh: kmh, size: 64, blinking: blinking);
    if (!blinking || onKeep == null) return sign;
    return Semantics(
      button: true,
      label: keepLabel,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onKeep, child: sign),
    );
  }
}
