import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// How far over the limit the driver is: not, a little (red-orange) or
/// clearly (red, blinking).
enum OverLevel { none, warn, critical }

/// Colours, levels and segments of the LED speed display (specs/susi-led.md).
class LedMath {
  static const amber = Color(0xFFFFB000);
  static const orange = Color(0xFFFF5A1F);
  static const red = Color(0xFFFF2020);

  /// Alpha of an unlit segment.
  static const unlit = 0.12;

  /// Lowest alpha of a blinking digit: never fully off.
  static const blinkLow = 0.35;

  /// Alpha at a point (0 to 1) of the one second blink cycle.
  static double blinkAlpha(double phase) => phase < 0.6 ? 1 : blinkLow;

  /// Over the limit from +1 km/h; clearly over above +10 km/h or +15 percent,
  /// whichever is more. Without a limit never over.
  static OverLevel level(double kmh, int? limit) {
    if (limit == null || kmh < limit + 1) return OverLevel.none;
    return kmh > limit + math.max(10.0, limit * 0.15) ? OverLevel.critical : OverLevel.warn;
  }

  static Color color(OverLevel level) => switch (level) {
        OverLevel.none => amber,
        OverLevel.warn => orange,
        OverLevel.critical => red,
      };

  /// The three characters of a speed: leading zeros are blank (unlit), the
  /// last digit always shows. Above 999 it stays at 999.
  static List<String> speedChars(int kmh) {
    final text = kmh.clamp(0, 999).toString().padLeft(3);
    return text.split('');
  }

  /// The same for the limit; null shows "---".
  static const _digits = {
    '0': 'abcdef',
    '1': 'bc',
    '2': 'abdeg',
    '3': 'abcdg',
    '4': 'bcfg',
    '5': 'acdfg',
    '6': 'acdefg',
    '7': 'abc',
    '8': 'abcdefg',
    '9': 'abcdfg',
    '-': 'g',
  };

  /// The lit segments (letters a to g, clockwise from the top, g in the
  /// middle) of a character; a blank has none.
  static String segments(String char) => _digits[char] ?? '';
}

/// Paints blank-or-digit characters as seven-segment LEDs, slightly slanted.
/// Unlit segments stay faintly visible, lit ones glow softly.
class SevenSegmentPainter extends CustomPainter {
  final List<String> chars;
  final Color color;

  /// Alpha of the whole lit part (blinking).
  final double alpha;
  final bool glow;

  /// Alpha of the unlit segments; 0 shows only the lit ones.
  final double unlit;

  const SevenSegmentPainter({
    required this.chars,
    required this.color,
    this.alpha = 1,
    this.glow = true,
    this.unlit = LedMath.unlit,
  });

  /// Width of one digit cell for a digit height.
  static double cellWidth(double height) => height * 0.62;

  static const _slant = 0.14; // about 8 degrees

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final t = h * 0.12;
    final w = cellWidth(h);
    final inner = w - t * 1.6;
    canvas.save();
    // Slant around the baseline.
    canvas.translate(t * 0.8, 0);
    canvas.transform(Matrix4.skewX(-_slant).storage..[12] = _slant * h);
    for (var i = 0; i < chars.length; i++) {
      canvas.save();
      canvas.translate(i * w, 0);
      _digit(canvas, chars[i], inner, h - t, t);
      canvas.restore();
    }
    canvas.restore();
  }

  void _digit(Canvas canvas, String char, double w, double h, double t) {
    final lit = LedMath.segments(char);
    final off = Paint()..color = color.withValues(alpha: unlit);
    final on = Paint()..color = color.withValues(alpha: alpha);
    final halo = Paint()
      ..color = color.withValues(alpha: 0.45 * alpha)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, t * 0.9);
    final half = t / 2;
    final top = half, mid = h / 2 + half, bottom = h + half;
    final paths = {
      'a': _horizontal(half + 1, w - half - 1, top, t),
      'g': _horizontal(half + 1, w - half - 1, mid, t),
      'd': _horizontal(half + 1, w - half - 1, bottom, t),
      'f': _vertical(half, top + 1, mid - 1, t),
      'b': _vertical(w - half, top + 1, mid - 1, t),
      'e': _vertical(half, mid + 1, bottom - 1, t),
      'c': _vertical(w - half, mid + 1, bottom - 1, t),
    };
    for (final e in paths.entries) {
      if (!lit.contains(e.key)) canvas.drawPath(e.value, off);
    }
    for (final e in paths.entries) {
      if (!lit.contains(e.key)) continue;
      if (glow) canvas.drawPath(e.value, halo);
      canvas.drawPath(e.value, on);
    }
  }

  Path _horizontal(double x0, double x1, double y, double t) => Path()
    ..moveTo(x0, y)
    ..lineTo(x0 + t / 2, y - t / 2)
    ..lineTo(x1 - t / 2, y - t / 2)
    ..lineTo(x1, y)
    ..lineTo(x1 - t / 2, y + t / 2)
    ..lineTo(x0 + t / 2, y + t / 2)
    ..close();

  Path _vertical(double x, double y0, double y1, double t) => Path()
    ..moveTo(x, y0)
    ..lineTo(x + t / 2, y0 + t / 2)
    ..lineTo(x + t / 2, y1 - t / 2)
    ..lineTo(x, y1)
    ..lineTo(x - t / 2, y1 - t / 2)
    ..lineTo(x - t / 2, y0 + t / 2)
    ..close();

  @override
  bool shouldRepaint(SevenSegmentPainter old) =>
      old.color != color || old.alpha != alpha || old.glow != glow || old.unlit != unlit || !_same(old.chars);

  bool _same(List<String> other) {
    if (other.length != chars.length) return false;
    for (var i = 0; i < chars.length; i++) {
      if (other[i] != chars[i]) return false;
    }
    return true;
  }
}

/// A row of LED digits of a given height.
class LedNumber extends StatelessWidget {
  final List<String> chars;
  final double height;
  final Color color;
  final double alpha;
  final bool glow;
  final double unlit;

  const LedNumber({
    super.key,
    required this.chars,
    required this.height,
    required this.color,
    this.alpha = 1,
    this.glow = true,
    this.unlit = LedMath.unlit,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size(SevenSegmentPainter.cellWidth(height) * chars.length, height),
        painter: SevenSegmentPainter(chars: chars, color: color, alpha: alpha, glow: glow, unlit: unlit),
      );
}
