import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'palette.dart';

/// How far over the limit the driver is: below, a little (amber) or clearly
/// (red).
enum OverLevel { none, warn, critical }

/// The geometry and the colours of the analogue dial (specs/susi-tacho.md).
/// The scale runs 0 to 240 km/h over 270 degrees, from bottom left clockwise
/// to bottom right.
class DialMath {
  static const maxKmh = 240.0;
  static const start = 3 * math.pi / 4;
  static const sweep = 3 * math.pi / 2;

  /// Below this speed the needle rests on 0 (GPS noise).
  static const noise = 3.0;

  /// Canvas angle in radians of a speed on the scale.
  static double angle(double kmh) => start + sweep * (kmh.clamp(0.0, maxKmh) / maxKmh);

  /// The speed the needle shows: GPS noise is cut off.
  static double needleKmh(double kmh) => kmh < noise ? 0 : kmh;

  /// Amber from limit +1, red from limit +10 percent or +5 km/h, whichever is
  /// more.
  static OverLevel level(double kmh, int? limit) {
    if (limit == null || kmh < limit + 1) return OverLevel.none;
    return kmh >= limit + math.max(5.0, limit * 0.1) ? OverLevel.critical : OverLevel.warn;
  }
}

/// Face, ring, ticks, numbers, limit mark and needle in one painter.
class DialPainter extends CustomPainter {
  final double kmh;
  final double? limit;
  final OverLevel level;
  final bool dark, compact;

  const DialPainter({
    required this.kmh,
    required this.limit,
    required this.level,
    required this.dark,
    required this.compact,
  });

  Color get _disc => dark ? const Color(0xFF15171A) : const Color(0xFFF8F9FA);
  Color get _mark => dark ? const Color(0xFFF1F3F4) : ink;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.shortestSide;
    final c = size.center(Offset.zero);
    final r = d / 2;
    final ring = level == OverLevel.critical ? hazardRed : neutralGrey;
    canvas.drawCircle(c, r, Paint()..color = ring);
    canvas.drawCircle(c, r - 4, Paint()..color = _disc);
    _scale(canvas, c, d);
    _limit(canvas, c, d);
    _needle(canvas, c, d);
  }

  Offset _at(Offset c, double radius, double angle) =>
      c + Offset(math.cos(angle), math.sin(angle)) * radius;

  void _scale(Canvas canvas, Offset c, double d) {
    final outer = d / 2 - 6;
    final fine = !compact && d >= 150;
    for (var v = 0; v <= DialMath.maxKmh; v += 5) {
      final major = v % 20 == 0, mid = v % 10 == 0;
      if (!major && !mid && !fine) continue;
      final len = d * (major ? 0.07 : mid ? 0.05 : 0.03);
      final width = major ? 3.0 : mid ? 2.0 : 1.0;
      final paint = Paint()
        ..strokeWidth = width
        ..color = major ? _mark : _mark.withValues(alpha: 0.7);
      final a = DialMath.angle(v.toDouble());
      canvas.drawLine(_at(c, outer, a), _at(c, outer - len, a), paint);
      if (major && (!compact || v % 40 == 0)) {
        final label = TextPainter(
          text: TextSpan(
              text: '$v',
              style: TextStyle(
                  color: _mark, fontWeight: FontWeight.w700, fontSize: math.max(11, d * 0.075))),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = _at(c, outer - d * 0.07 - label.height * 0.8, a);
        label.paint(canvas, p - Offset(label.width / 2, label.height / 2));
        label.dispose();
      }
    }
  }

  void _limit(Canvas canvas, Offset c, double d) {
    final lim = limit;
    if (lim == null) return;
    final outer = d / 2 - 6;
    final a = DialMath.angle(lim);
    canvas.drawArc(Rect.fromCircle(center: c, radius: outer + 1.5), a,
        DialMath.angle(DialMath.maxKmh) - a, false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = hazardRed);
    canvas.drawLine(_at(c, outer + 3, a), _at(c, outer - 6, a),
        Paint()..strokeWidth = 4..color = hazardRed);
    final lv = DialMath.needleKmh(kmh);
    if (level != OverLevel.none && lv > lim) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: outer - d * 0.08), a,
          DialMath.angle(lv) - a, false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = level == OverLevel.critical ? hazardRed : warnAmber);
    }
  }

  void _needle(Canvas canvas, Offset c, double d) {
    final a = DialMath.angle(DialMath.needleKmh(kmh));
    final dir = Offset(math.cos(a), math.sin(a));
    final side = Offset(-dir.dy, dir.dx);
    final tip = c + dir * (d * 0.42);
    final tail = c - dir * (d * 0.10);
    final path = Path()
      ..moveTo((tip + side * 0.5).dx, (tip + side * 0.5).dy)
      ..lineTo((tail + side * 2.5).dx, (tail + side * 2.5).dy)
      ..lineTo((tail - side * 2.5).dx, (tail - side * 2.5).dy)
      ..lineTo((tip - side * 0.5).dx, (tip - side * 0.5).dy)
      ..close();
    canvas.drawPath(path.shift(const Offset(0, 1)),
        Paint()..color = const Color(0x66000000));
    canvas.drawPath(path, Paint()..color = hazardRed);
    final hub = d * 0.07;
    canvas.drawCircle(c, hub + 2, Paint()..color = _mark);
    canvas.drawCircle(c, hub, Paint()..color = stopButton);
    canvas.drawCircle(c, hub * 0.3, Paint()..color = _mark.withValues(alpha: 0.6));
  }

  @override
  bool shouldRepaint(DialPainter old) =>
      old.kmh != kmh ||
      old.limit != limit ||
      old.level != level ||
      old.dark != dark ||
      old.compact != compact;
}
