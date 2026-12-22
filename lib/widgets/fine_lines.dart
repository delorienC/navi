import 'package:material_ui/material_ui.dart';

import 'led_digits.dart';

/// One number of the "what it would cost" lines: value, digit places, unit.
class FinePart {
  final int value;
  final int places;
  final String unit;
  const FinePart(this.value, this.places, this.unit);
}

/// A line of the fine display (layout by Susi, specs/susi-strafe.md): seven
/// segment numbers with a small unit text behind each, right aligned. The place
/// is always reserved, so nothing jumps. Like the speed, every place shows its
/// dark unlit segments and a dim unit when [shaded] (Dimitrios, 2026-12-21);
/// what [parts] holds lights up. Not shaded and without parts it stays empty.
class FineLine extends StatelessWidget {
  /// What the line can show at most (sets the reserved width).
  final List<FinePart> slots;

  /// What it shows now: some of [slots], in order; empty shows nothing.
  final List<FinePart> parts;
  final Color color;
  final double digit;
  final double fontSize;
  final bool shaded;

  const FineLine({
    super.key,
    required this.slots,
    required this.parts,
    required this.color,
    required this.digit,
    required this.fontSize,
    this.shaded = false,
  });

  /// Alpha of a unit whose number is dark.
  static const unitUnlit = 0.18;

  static const _gap = 3.0;
  static const _between = 6.0;

  double _unit() => fontSize * 1.1;

  double _width(FinePart p) =>
      SevenSegmentPainter.cellWidth(digit) * p.places + _gap + _unit();

  /// Width of the reserved place.
  double get width =>
      slots.fold(0.0, (sum, p) => sum + _width(p)) +
      _between * (slots.length - 1);

  /// Height of the reserved place.
  double get height => digit * 1.12;

  Widget _part(FinePart p, {bool lit = true}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      LedNumber(
        chars: lit ? p.value.toString().padLeft(p.places).split('') : List.filled(p.places, ' '),
        height: digit,
        color: color,
        glow: false,
      ),
      const SizedBox(width: _gap),
      Text(
        p.unit,
        style: TextStyle(
          fontSize: fontSize,
          height: 1,
          fontWeight: FontWeight.bold,
          color: color.withValues(alpha: lit ? 0.8 : unitUnlit),
        ),
      ),
    ],
  );

  /// A place of [slots]: lit with its part, else dark.
  Widget _slot(FinePart slot) {
    for (final p in parts) {
      if (p.unit == slot.unit) return _part(p);
    }
    return _part(slot, lit: false);
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: shaded
            ? FittedBox(
                fit: BoxFit.scaleDown, // larger text sizes shrink it, never overflow
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < slots.length; i++) ...[
                      if (i > 0) const SizedBox(width: _between),
                      _slot(slots[i]),
                    ],
                  ],
                ),
              )
            : parts.isEmpty
            ? null
            : FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < parts.length; i++) ...[
                      if (i > 0) const SizedBox(width: _between),
                      _part(parts[i]),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}
