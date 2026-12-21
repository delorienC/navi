import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'drive_hint_badge.dart';
import 'led_blink.dart';
import 'led_digits.dart';
import 'led_lamps.dart';

/// The own speed as a retro seven-segment LED display (layout by Susi,
/// specs/susi-led.md): a dark housing with the speed, the limit as a second
/// green line and a strip of three lamps (too fast, curve, hazard). The places stay reserved, so nothing jumps. It is not operated
/// and lets taps through to the map.
class Speedometer extends StatelessWidget {
  /// Speed in m/s.
  final double speed;

  /// The limit shown on the map; null: "---".
  final int? limit;
  final bool over;
  final DriveHint? hint;

  /// Portrait: the housing is as wide as [width], digits up to 120 dp.
  final bool portrait;

  /// Width of the housing (the column or the screen minus the margins).
  final double width;

  /// Landscape: the measured height of the gap; the digits follow it.
  final double gap;

  const Speedometer({
    super.key,
    required this.speed,
    required this.limit,
    required this.over,
    this.hint,
    this.portrait = false,
    this.width = 330,
    this.gap = 200,
  });

  static const _housing = Color(0xFF0B0B0D);
  static const _rim = Color(0xFF3A3A40);

  @override
  Widget build(BuildContext context) {
    final kmh = (speed * 3.6).round();
    final lim = limit;
    final level = over && LedMath.level(speed * 3.6, lim) == OverLevel.none
        ? OverLevel.warn
        : LedMath.level(speed * 3.6, lim);
    final base = Texts.ledSemantics(kmh, lim);
    final label = over && lim != null
        ? '$base ${Texts.tooFastSemantics(lim)}'
        : base;
    // Digit height H: the digit block is 2.0 x H wide (specs/susi-osm.md).
    final side = portrait ? 72.0 : 54.0;
    final h = portrait
        ? math.min((width - 16 - side) / 2, 120.0)
        : math.min(math.min((width - 16 - side) / 2, gap - 20), 112.0);
    final compact = !portrait && h < 56;
    final digit = compact ? 48.0 : h;
    final tooFast = over || level != OverLevel.none;
    LedLamps lamps(double size, Axis axis) => LedLamps(
      compact: compact,
      size: size,
      axis: axis,
      tooFast: tooFast,
      tooFastBlink: level == OverLevel.critical,
      curve: hint == DriveHint.curve,
      hazard: hint == DriveHint.brake,
    );
    final zone = compact ? 44.0 : side;
    final boxHeight = portrait
        ? digit + 24
        : (compact ? 64.0 : math.min(gap - 4, 124.0));
    final housing = Container(
      width: compact ? 2.0 * digit + 16 + zone : width,
      height: boxHeight,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _housing,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _rim, width: 3),
        boxShadow: const [
          BoxShadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Center(
              child: SizedBox(
                width: 2.0 * digit,
                child: _speed(
                  level,
                  kmh,
                  digit,
                  glow: !compact && (portrait || digit >= 80),
                ),
              ),
            ),
          ),
          SizedBox(
            width: zone,
            child: _zone(
              lim,
              compact,
              portrait,
              level,
              lamps(
                compact ? 8 : (portrait ? 22 : 18),
                portrait || compact ? Axis.horizontal : Axis.vertical,
              ),
            ),
          ),
        ],
      ),
    );
    return IgnorePointer(
      child: Stack(
        children: [
          Semantics(
            label: label,
            liveRegion: over,
            excludeSemantics: true,
            child: RepaintBoundary(child: housing),
          ),
          if (hint != null)
            Semantics(
              liveRegion: true,
              label: hint == DriveHint.brake
                  ? Texts.brakeHintLabel
                  : Texts.curveHintLabel,
              child: const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  Widget _speed(OverLevel level, int kmh, double height, {required bool glow}) {
    final color = LedMath.color(level);
    return LedBlink(
      active: level == OverLevel.critical,
      builder: (_, alpha) => LedNumber(
        chars: LedMath.speedChars(kmh),
        height: height,
        color: color,
        alpha: alpha,
        glow: glow,
      ),
    );
  }

  Widget _zone(
    int? lim,
    bool compact,
    bool portrait,
    OverLevel level,
    Widget lamps,
  ) {
    final limitText = lim == null ? Texts.ledNoLimit : '$lim';
    if (compact) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            limitText,
            style: const TextStyle(
              fontSize: 14,
              color: LedMath.green,
              fontWeight: FontWeight.w700,
            ),
          ),
          lamps,
        ],
      );
    }
    final unit = Text(
      Texts.ledUnit,
      style: TextStyle(
        fontSize: 10,
        height: 1,
        color: LedMath.color(level).withValues(alpha: 0.6),
      ),
    );
    final limitBlock = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          Texts.ledLimit,
          style: TextStyle(
            fontSize: 9,
            height: 1,
            color: LedMath.green,
            fontWeight: FontWeight.w700,
          ),
        ),
        LedNumber(
          chars: LedMath.limitChars(lim),
          height: portrait ? 28 : 22,
          color: LedMath.green,
          alpha: lim == null ? 0.4 : 1,
          glow: false,
        ),
      ],
    );
    // Never taller than the housing: it shrinks a little instead of overflowing.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: portrait ? 72 : 54,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [lamps, limitBlock, unit],
        ),
      ),
    );
  }
}
