import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import '../logic/own_limit.dart';
import '../texts_mic.dart';
import '../texts_town.dart';
import 'breathe.dart';
import 'palette.dart';
import 'tempo_sign.dart';
import 'town_sign.dart';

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

  /// No number, but the own limit just ended: the lifting sign stands here
  /// for a few seconds, grey and not blinking.
  final bool lifted;

  /// Tells one ending from the next, so the sign shows again for each.
  final int liftId;

  /// The town limit holds: a small town sign sits on the big sign.
  final bool town;

  const MapLimitSign(
      {super.key,
      required this.limit,
      this.blinking = false,
      this.keepLabel,
      this.onKeep,
      this.lifted = false,
      this.liftId = 0,
      this.town = false});

  @override
  Widget build(BuildContext context) {
    final lim = limit;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: lim == null
          ? (lifted
              ? KeyedSubtree(key: ValueKey('lifted$liftId'), child: const _LiftedSign(size: 64))
              : const SizedBox.shrink(key: ValueKey('none')))
          : KeyedSubtree(key: ValueKey(lim), child: _sign(lim)),
    );
  }

  Widget _sign(int kmh) {
    var sign = SpeedLimitSign(kmh: kmh, size: 64, blinking: blinking);
    if (town && !blinking) {
      return Semantics(
        label: TownTexts.townSignSemantics,
        excludeSemantics: true,
        child: SizedBox(
          width: 72,
          height: 72,
          child: Stack(clipBehavior: Clip.none, children: [
            sign,
            const Positioned(right: -6, bottom: -2, child: TownSign(width: 30)),
          ]),
        ),
      );
    }
    if (!blinking || onKeep == null) return sign;
    return Semantics(
      button: true,
      label: keepLabel,
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onKeep, child: sign),
    );
  }
}

/// The lifting sign in the place of the big limit sign: a grey disc with three
/// diagonal bars, the same size as the number sign.
class _LiftedSign extends StatelessWidget {
  final double size;

  const _LiftedSign({required this.size});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(seconds: 5),
      builder: (_, t, child) => t >= 1 ? const SizedBox.shrink() : child!,
      child: _sign(),
    );
  }

  Widget _sign() {
    return Semantics(
      liveRegion: true,
      label: MicTexts.limitEnded,
      excludeSemantics: true,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: TempoSign(
            sign: liftSign,
            state: TempoSignState.grey,
            diameter: size,
            semanticsLabel: '',
            onTap: () {},
          ),
        ),
      ),
    );
  }
}
