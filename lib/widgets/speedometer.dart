import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'app_theme.dart';
import 'breathe.dart';
import 'drive_hint_badge.dart';
import 'palette.dart';

/// The own speed as an open arc (270 degrees, open at the bottom, so it is
/// not mistaken for a traffic sign) with its warnings around it (layout by
/// Susi): left "too fast", right the drive hint (curve or full braking), below
/// the air pressure of the phone's barometer. The places stay reserved, so
/// nothing jumps. It is not operated and lets taps through to the map.
class Speedometer extends StatelessWidget {
  /// Speed in m/s.
  final double speed;

  /// The limit shown on the map, for the scale and the screen reader.
  final int? limit;
  final bool over;
  final DriveHint? hint;

  /// Air pressure in hPa; null: no barometer, nothing is shown.
  final double? pressure;

  /// The pressure falls fast: arrow in the pill.
  final bool pressureDropping;

  /// The first minute of the fall: a short text instead of the number.
  final bool pressureAlert;

  /// Diameter of the arc in dp.
  final double dial;

  /// A card behind it (portrait): else it would vanish on the map.
  final bool card;

  /// Not enough room for the arc: only a pill with the number.
  final bool compact;

  const Speedometer({
    super.key,
    required this.speed,
    required this.limit,
    required this.over,
    this.hint,
    this.pressure,
    this.pressureDropping = false,
    this.pressureAlert = false,
    this.dial = 112,
    this.card = false,
    this.compact = false,
  });

  /// Without a limit the arc is full at this speed in km/h.
  static const scaleNoLimit = 160.0;

  /// With a limit it is full at this share of the limit.
  static const scaleOverLimit = 1.3;

  /// How full the arc is, 0 to 1.
  static double share(double kmh, int? limit) =>
      (kmh / (limit == null ? scaleNoLimit : limit * scaleOverLimit)).clamp(0.0, 1.0);

  static const badge = 56.0;

  @override
  Widget build(BuildContext context) {
    final kmh = (speed * 3.6).round();
    final lim = limit;
    final base = lim == null
        ? Texts.speedometerSemantics(kmh)
        : Texts.speedometerWithLimitSemantics(kmh, lim);
    final label = over && lim != null ? '$base ${Texts.tooFastSemantics(lim)}' : base;
    final core = ExcludeSemantics(child: compact ? _pill(context, kmh) : _dial(context, kmh));
    final row = Row(mainAxisSize: MainAxisSize.min, children: [
      _slot(over
          ? Breathe(
              active: true,
              low: 0.5,
              child: Material(
                elevation: 4,
                shape: const CircleBorder(side: BorderSide(color: Colors.white, width: 3)),
                color: warnAmber,
                child: const SizedBox(
                    width: badge,
                    height: badge,
                    child: Icon(Icons.speed, size: 30, color: ink)),
              ))
          : null),
      const SizedBox(width: 8),
      core,
      const SizedBox(width: 8),
      _slot(hint == null ? null : DriveHintBadge(hint: hint!, size: badge)),
    ]);
    final content = Column(mainAxisSize: MainAxisSize.min, children: [row, _pressure(context)]);
    return IgnorePointer(
      child: Semantics(
        label: label,
        liveRegion: over,
        child: card
              ? Material(
                  elevation: 4,
                  color: context.panelColor,
                  shape: RoundedRectangleBorder(
                    side: context.panelEdge,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Padding(padding: const EdgeInsets.all(8), child: content),
                )
              : content,
      ),
    );
  }

  /// A reserved place of the size of a badge.
  Widget _slot(Widget? child) => SizedBox(
        width: badge,
        height: badge,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          child: child ?? const SizedBox.shrink(),
        ),
      );

  Color _bar(BuildContext context) =>
      over ? warnAmber : (context.isDark ? context.linkColor : routeBlue);

  Widget _dial(BuildContext context, int kmh) {
    final numberColor = over ? warnAmber : context.textColor;
    final arc = SizedBox(
      width: dial,
      height: dial,
      child: CustomPaint(
        painter: _ArcPainter(
          share: share(speed * 3.6, limit),
          track: context.lineColor,
          bar: _bar(context),
          stroke: 10,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$kmh',
                  style: TextStyle(fontSize: 44, fontWeight: FontWeight.w700, color: numberColor)),
              Text(Texts.speedometerUnit,
                  style: TextStyle(fontSize: 12, color: context.softTextColor)),
            ]),
          ),
        ),
      ),
    );
    return Breathe(active: over, low: 0.5, child: arc);
  }

  Widget _pill(BuildContext context, int kmh) {
    return Breathe(
      active: over,
      low: 0.5,
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(28),
        color: context.panelColor,
        child: Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Text('$kmh',
                style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    color: over ? warnAmber : context.textColor)),
            const SizedBox(width: 4),
            Text(Texts.speedometerUnit,
                style: TextStyle(fontSize: 12, color: context.softTextColor)),
          ]),
        ),
      ),
    );
  }

  Widget _pressure(BuildContext context) {
    final p = pressure;
    if (p == null) return const SizedBox.shrink();
    final hpa = p.round();
    final alert = pressureAlert;
    final text = alert ? Texts.pressureDropLabel : Texts.pressureValue(hpa);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(
        liveRegion: alert,
        label: alert ? Texts.pressureDropMessage : Texts.pressureSemantics(hpa),
        excludeSemantics: true,
        child: Material(
          color: alert ? warnAmber : context.raisedColor,
          borderRadius: BorderRadius.circular(18),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.compress, size: 18, color: alert ? ink : context.softTextColor),
              if (pressureDropping)
                Icon(Icons.arrow_downward, size: 18, color: alert ? ink : context.softTextColor),
              const SizedBox(width: 6),
              Text(text,
                  style: TextStyle(
                      fontSize: 14, color: alert ? ink : context.softTextColor)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A 270 degree arc, open at the bottom.
class _ArcPainter extends CustomPainter {
  final double share, stroke;
  final Color track, bar;

  const _ArcPainter(
      {required this.share, required this.track, required this.bar, required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    const start = 3 * math.pi / 4;
    const sweep = 3 * math.pi / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, start, sweep, false, paint..color = track);
    if (share > 0) canvas.drawArc(rect, start, sweep * share, false, paint..color = bar);
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.share != share || old.track != track || old.bar != bar;
}
