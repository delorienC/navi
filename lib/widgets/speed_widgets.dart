import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import '../logic/own_limit.dart';
import '../logic/time_window.dart';
import '../texts_timed.dart';
import 'time_board.dart';
import '../texts_length.dart';
import '../texts_mic.dart';
import '../texts_own_marks.dart';
import '../texts_town.dart';
import 'palette.dart';
import 'tempo_sign.dart';
import 'town_sign.dart';

/// Speed limit sign: round, white, red ring. Only the number, like the real sign.
class SpeedLimitSign extends StatelessWidget {
  final int kmh;
  final double size;

  /// Set by the driver, not read from the map.
  final bool own;

  const SpeedLimitSign({super.key, required this.kmh, this.size = 64, this.own = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: own ? OwnMarkTexts.semantics(kmh) : '${Texts.speedLimitLabel}: $kmh',
      excludeSemantics: true,
      child: Material(
        elevation: 4,
        shape: const CircleBorder(),
        color: Colors.white,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: hazardRed, width: size * limitRingWidth),
          ),
          child: Center(
            child: LimitNumber(kmh: kmh, size: size),
          ),
        ),
      ),
    );
  }
}

/// Measures like the road sign (Zeichen 274), as parts of its diameter: the red
/// ring, the height of the digits and the widest the number gets.
const limitRingWidth = 0.1, limitDigitHeight = 0.44, _limitNumberWidth = 0.68;

/// Height of a digit as part of the font size.
const digitHeightOfFont = 0.711;

/// The number on the sign: as high as on the road sign and narrowed to fit, as
/// the narrow letters there do. Three digits are a little lower as well. It
/// does not follow the text size setting: the sign is as big as it is.
class LimitNumber extends StatelessWidget {
  final int kmh;

  /// Diameter of the sign.
  final double size;

  const LimitNumber({super.key, required this.kmh, required this.size});

  /// The most a number is narrowed before it gets lower instead.
  static const _narrowest = 0.8;

  TextStyle _style(double fontSize) =>
      TextStyle(fontSize: fontSize, height: 1, fontWeight: FontWeight.w800, color: ink);

  @override
  Widget build(BuildContext context) {
    final text = '$kmh';
    var fontSize = size * limitDigitHeight / digitHeightOfFont;
    final painter = TextPainter(
      text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(_style(fontSize))),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width;
    painter.dispose();
    final most = size * _limitNumberWidth;
    var narrow = math.min(1.0, most / width);
    if (narrow < _narrowest) {
      fontSize *= narrow / _narrowest;
      narrow = _narrowest;
    }
    return Transform.scale(
      scaleX: narrow,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
        textScaler: TextScaler.noScaling,
        style: _style(fontSize),
      ),
    );
  }
}

/// The limit sign from the map at the right of the map, 64 dp. Without
/// a limit nothing shows.
class MapLimitSign extends StatelessWidget {
  final int? limit;

  /// The limit was set by the driver.
  final bool own;

  /// No number, but the own limit just ended: the lifting sign stands here
  /// for a few seconds, grey and not blinking.
  final bool lifted;

  /// Tells one ending from the next, so the sign shows again for each.
  final int liftId;

  /// The town limit holds: a small town sign sits on the big sign.
  final bool town;

  /// Not 0: the town began by itself ([pulseId] tells which time), so the
  /// badge pulses once and a screen reader says so.
  final int pulseId;

  /// What a screen reader says for the lifting sign, null: the usual text.
  final String? liftLabel;

  /// The hours of the own limit shown: a board with them sits under the sign.
  final TimeWindow? window;

  /// Diameter of the sign.
  final double size;

  /// Metres the limit still holds, null without a length.
  final double? left;

  /// Metres behind the car where "minus" has just put this limit; shown in the
  /// place of the board of what is left.
  final int? behind;

  const MapLimitSign({
    super.key,
    required this.limit,
    this.size = 64,
    this.left,
    this.behind,
    this.own = false,
    this.lifted = false,
    this.liftId = 0,
    this.town = false,
    this.pulseId = 0,
    this.liftLabel,
    this.window,
  });

  /// This sign with the board of where it has just been put.
  MapLimitSign putBehind(int meters) => MapLimitSign(
    limit: limit,
    size: size,
    left: left,
    behind: meters,
    own: own,
    lifted: lifted,
    liftId: liftId,
    town: town,
    pulseId: pulseId,
    liftLabel: liftLabel,
    window: window,
  );

  @override
  Widget build(BuildContext context) {
    final lim = limit;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: lim == null
          ? (lifted
                ? KeyedSubtree(
                    key: ValueKey('lifted$liftId'),
                    child: _LiftedSign(size: size, label: liftLabel ?? MicTexts.limitEnded),
                  )
                : const SizedBox.shrink(key: ValueKey('none')))
          : KeyedSubtree(key: ValueKey('$lim${window ?? ''}'), child: _sign(lim)),
    );
  }

  Widget _sign(int kmh) {
    // How far the limit still holds stands right below the sign, above the
    // hours.
    final rest = behind == null ? left : null;
    final disc = SpeedLimitSign(kmh: kmh, size: size, own: own);
    final back = behind;
    final Widget sign = back != null
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              disc,
              const SizedBox(height: 2),
              BehindBoard(meters: back, signSize: size),
            ],
          )
        : rest == null
        ? disc
        : Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              disc,
              const SizedBox(height: 2),
              Semantics(
                label: LengthTexts.limitRestSemantics(kmh, restSpokenMeters(rest)),
                excludeSemantics: true,
                child: RestBoard(left: rest),
              ),
            ],
          );
    final hours = window;
    if (hours != null && !town) {
      return Semantics(
        liveRegion: true,
        label: TimedTexts.semantics(kmh, hours),
        excludeSemantics: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            rest == null && back == null ? ExcludeSemantics(child: sign) : sign,
            const SizedBox(height: 4),
            ExcludeSemantics(
              child: TimeBoard(window: hours, narrow: size < 64 ? size : null),
            ),
          ],
        ),
      );
    }
    if (town) {
      return Semantics(
        liveRegion: pulseId != 0,
        label: pulseId != 0 ? TownTexts.townStartedAutoSemantics : TownTexts.townSignSemantics,
        excludeSemantics: true,
        child: SizedBox(
          width: size + 8,
          height: size + 8,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              sign,
              Positioned(
                right: -6,
                bottom: -2,
                child: pulseId == 0
                    ? TownSign(width: size * 30 / 64)
                    : _Pulse(
                        key: ValueKey('pulse$pulseId'),
                        child: TownSign(width: size * 30 / 64),
                      ),
              ),
            ],
          ),
        ),
      );
    }
    return sign;
  }
}

/// The lifting sign in the place of the big limit sign: a grey disc with three
/// diagonal bars, the same size as the number sign.
class _LiftedSign extends StatelessWidget {
  final double size;
  final String label;

  const _LiftedSign({required this.size, required this.label});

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
      label: label,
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

/// The badge grows once to 1.4 times and back in 600 ms; with reduced motion
/// it stays still.
class _Pulse extends StatelessWidget {
  final Widget child;

  const _Pulse({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      builder: (_, t, child) => Transform.scale(scale: 1 + 0.4 * (1 - (2 * t - 1).abs()), child: child),
      child: child,
    );
  }
}
