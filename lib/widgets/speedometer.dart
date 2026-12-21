import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/fine_announcer.dart';
import '../logic/fine_table.dart';
import '../texts.dart';
import 'drive_hint_badge.dart';
import 'fine_lines.dart';
import 'led_blink.dart';
import 'led_digits.dart';
import 'led_lamps.dart';

/// The most the portrait speedometer may take (Susi): 80 dp under 700 dp
/// screen height, 88 dp up to 840, 96 dp above, and the button row plus
/// speedometer together at most 24 % of the height.
double tachoMaxHeight(double screenHeight, double barHeight) {
  final cap = screenHeight < 700 ? 80.0 : (screenHeight <= 840 ? 88.0 : 96.0);
  return math.max(70.0, math.min(cap, 0.24 * screenHeight - barHeight));
}

/// The own speed as a retro seven-segment LED display (layout by Susi,
/// specs/susi-led.md): a dark housing with the speed and a strip of three lamps (too fast, curve, hazard). The places stay reserved, so nothing jumps. It is not operated
/// and lets taps through to the map.
class Speedometer extends StatefulWidget {
  /// Speed in m/s.
  final double speed;

  /// The limit shown on the map; it only sets the colour, the display
  /// itself does not show it (Dimitrios, 2026-12-21).
  final int? limit;
  final bool over;
  final DriveHint? hint;

  /// Portrait: the housing is as wide as [width], digits up to 120 dp.
  final bool portrait;

  /// Width of the housing (the column or the screen minus the margins).
  final double width;

  /// Landscape: the measured height of the gap; the digits follow it.
  final double gap;

  /// Show what the speed would cost (Dimitrios, 2026-12-21).
  final bool showFine;

  /// Portrait: the housing is at most this high (Susi: the map needs room).
  final double maxHeight;

  const Speedometer({
    super.key,
    required this.speed,
    required this.limit,
    required this.over,
    this.hint,
    this.portrait = false,
    this.width = 330,
    this.gap = 200,
    this.showFine = true,
    this.maxHeight = 144,
  });

  @override
  State<Speedometer> createState() => _SpeedometerState();
}

class _SpeedometerState extends State<Speedometer> {
  static const _housing = Color(0xFF0B0B0D);
  static const _rim = Color(0xFF3A3A40);

  final _tracker = FineTracker();
  final _announcer = FineAnnouncer();
  String? _announce;

  @override
  Widget build(BuildContext context) {
    final speed = widget.speed, limit = widget.limit, over = widget.over;
    final hint = widget.hint, portrait = widget.portrait;
    final width = widget.width, gap = widget.gap;
    final kmh = (speed * 3.6).round();
    final lim = limit;
    final level = over && LedMath.level(speed * 3.6, lim) == OverLevel.none
        ? OverLevel.warn
        : LedMath.level(speed * 3.6, lim);
    final base = Texts.ledSemantics(kmh, lim);
    // The fine follows the shown km/h, so display and fine never disagree.
    final computed = _tracker.update(kmh.toDouble(), lim);
    final fine = widget.showFine ? computed : null;
    if (_announcer.update(fine)) {
      _announce = Texts.fineAnnounce(fine!.points, fine.banMonths);
    } else if (fine == null) {
      _announce = null;
    }
    final String label;
    if (fine != null) {
      label = '$base ${Texts.fineSemantics(fine.euro, fine.points, fine.banMonths)}';
    } else {
      label = over && lim != null ? '$base ${Texts.tooFastSemantics(lim)}' : base;
    }
    // Digit height H: the digit block is 2.0 x H wide (specs/susi-osm.md).
    // Portrait: the right 40 % is the fine column (Susi, STRAFE HOCHKANT).
    final side = portrait ? 0.4 * width : 110.0;
    final h = portrait
        ? math.min(math.min((width - 16 - side) / 2, 120.0), widget.maxHeight - 24)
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
    final zone = compact ? 60.0 : side;
    // Portrait rows: lamps 20 dp, then two fine lines, in what the height leaves.
    final portraitFine = math.max(20.0, math.min(22.0, ((h + 24) - 14 - 20) / 2 / 1.12));
    final lampSize = compact ? 14.0 : (portrait ? 20.0 : 26.0);
    final boxHeight = portrait
        ? digit + 24
        : (compact ? math.min(gap - 4, 76.0) : math.min(gap - 4, 124.0));
    // Digits of the fine (specs/susi-strafe.md, GRÖSSER): big enough to read at
    // a glance; compact takes what the height leaves, under 12 dp it drops.
    final fineSize = portrait
        ? portraitFine
        : compact
            ? math.min(16.0, (boxHeight - 22 - 14) / 2 / 1.12)
            : 22.0;
    final fineFont = portrait ? 13.0 : (compact ? 10.0 : 13.0);
    final fineColor = fine == null
        ? LedMath.amber
        : (fine.banMonths > 0
            ? LedMath.red
            : LedMath.color(level == OverLevel.none ? OverLevel.warn : level));
    final housing = Container(
      width: compact ? 2.0 * digit + 16 + zone : width,
      height: boxHeight,
      padding: portrait ? const EdgeInsets.all(4).copyWith(left: 8, right: 8) : const EdgeInsets.all(8),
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
                width: portrait ? null : 2.0 * digit,
                child: _speed(
                  level,
                  kmh,
                  digit,
                  glow: !compact && (portrait || digit >= 80),
                  unit: portrait,
                ),
              ),
            ),
          ),
          SizedBox(
            width: zone,
            child: _zone(
              compact,
              level,
              lamps(lampSize, Axis.horizontal),
              portrait: portrait,
              fine: fine,
              fineSize: fineSize,
              fineFont: fineFont,
              fineColor: fineColor,
              // Too little height: the lines go before the lamps shrink.
              fineRoom: compact
                  ? fineSize >= 12
                  : (boxHeight - 22) / (lampSize + 21 + 2 * (fineSize * 1.12 + 3)) >= 0.85,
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
            liveRegion: over && fine == null,
            excludeSemantics: true,
            child: RepaintBoundary(child: housing),
          ),
          if (_announce != null)
            Semantics(liveRegion: true, label: _announce, child: const SizedBox.shrink()),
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

  Widget _speed(OverLevel level, int kmh, double height,
      {required bool glow, bool unit = false}) {
    final color = LedMath.color(level);
    final number = LedBlink(
      active: level == OverLevel.critical,
      builder: (_, alpha) => LedNumber(
        chars: LedMath.speedChars(kmh),
        height: height,
        color: color,
        alpha: alpha,
        glow: glow,
      ),
    );
    if (!unit) return number;
    // Portrait: "km/h" small and centred in front of the digits (Dimitrios,
    // 2026-12-21); it shrinks with them if the place gets narrow.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(Texts.ledUnit,
            style: TextStyle(fontSize: 11, height: 1, color: color.withValues(alpha: 0.6))),
        const SizedBox(width: 6),
        number,
      ]),
    );
  }

  Widget _zone(
    bool compact,
    OverLevel level,
    Widget lamps, {
    required Fine? fine,
    required double fineSize,
    required double fineFont,
    required Color fineColor,
    required bool fineRoom,
    bool portrait = false,
  }) {
    final fontSize = fineFont;
    // Points (and months) above the lamps, the amount under them; the places
    // stay reserved, so nothing jumps (specs/susi-strafe.md).
    Widget line(List<FinePart> slots, List<FinePart> parts) => FineLine(
          slots: slots,
          parts: parts,
          color: fineColor,
          digit: fineSize,
          fontSize: fontSize,
          shaded: widget.showFine,
        );
    const pointSlots = [FinePart(0, 1, Texts.fineUnitPoints), FinePart(0, 1, Texts.fineUnitMonths)];
    const euroSlots = [FinePart(0, 4, Texts.fineUnitEuro)];
    final f = fine;
    final top = line(pointSlots, [
      if (f != null && f.points > 0) FinePart(f.points, 1, Texts.fineUnitPoints),
      if (f != null && f.banMonths > 0) FinePart(f.banMonths, 1, Texts.fineUnitMonths),
    ]);
    final bottom = line(euroSlots, [if (f != null) FinePart(f.euro, 4, Texts.fineUnitEuro)]);
    const gap = SizedBox(height: 3);
    if (portrait) {
      // Never dropped: points and months, the lamps, the amount in three rows
      // (Dimitrios, 2026-12-21: as in landscape); only the width may shrink.
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [top, lamps, bottom],
        ),
      );
    }
    if (compact) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: fineRoom ? [top, lamps, bottom] : [lamps],
          ),
        ),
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
    // Never taller than the housing: it shrinks a little instead of overflowing.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (fineRoom) ...[top, gap],
          lamps,
          const SizedBox(height: 8),
          unit,
          if (fineRoom) ...[gap, bottom],
        ],
      ),
    );
  }
}
