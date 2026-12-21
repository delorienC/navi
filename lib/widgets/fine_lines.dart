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
/// is always reserved, so nothing jumps; without [parts] it stays empty.
class FineLine extends StatelessWidget {
  /// What the line can show at most (sets the reserved width).
  final List<FinePart> slots;

  /// What it shows now: some of [slots], in order; empty shows nothing.
  final List<FinePart> parts;
  final Color color;
  final double digit;
  final double fontSize;

  const FineLine({
    super.key,
    required this.slots,
    required this.parts,
    required this.color,
    required this.digit,
    required this.fontSize,
  });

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

  Widget _part(FinePart p) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      LedNumber(
        chars: p.value.toString().padLeft(p.places).split(''),
        height: digit,
        color: color,
        glow: false,
        unlit: 0,
      ),
      const SizedBox(width: _gap),
      Text(
        p.unit,
        style: TextStyle(
          fontSize: fontSize,
          height: 1,
          fontWeight: FontWeight.bold,
          color: color.withValues(alpha: 0.8),
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: height,
        child: parts.isEmpty
            ? null
            : Align(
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
