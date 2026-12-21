import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'app_theme.dart';
import 'breathe.dart';
import 'drive_hint_badge.dart';
import 'palette.dart';
import 'speedometer_painter.dart';

/// The own speed as an analogue car dial (0 to 240 km/h over 270 degrees,
/// needle, limit mark; layout by Susi) with its warnings around it: left "too
/// fast", right the drive hint (curve or full braking), below the air pressure
/// of the phone's barometer. The places stay reserved, so nothing jumps. It is
/// not operated and lets taps through to the map.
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

  /// Diameter of the dial in dp.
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
    this.dial = 180,
    this.card = false,
    this.compact = false,
  });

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

  Widget _dial(BuildContext context, int kmh) {
    final level = DialMath.level(speed * 3.6, limit);
    final small = dial < 130;
    final numberColor = level == OverLevel.critical
        ? hazardRed
        : level == OverLevel.warn
            ? warnAmber
            : context.textColor;
    final isDark = context.isDark;
    return RepaintBoundary(
      child: SizedBox(
        width: dial,
        height: dial,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: speed * 3.6),
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
          builder: (_, v, _) => TweenAnimationBuilder<double>(
            tween: Tween(end: (limit ?? -1).toDouble()),
            duration: const Duration(milliseconds: 300),
            builder: (_, l, _) => CustomPaint(
              painter: DialPainter(
                kmh: v,
                limit: limit == null ? null : l,
                level: level,
                dark: isDark,
                compact: small,
              ),
              child: Stack(children: [
                Align(
                  alignment: const Alignment(0, 0.52),
                  child: Text('$kmh',
                      style: TextStyle(
                          fontSize: dial * 0.14,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: isDark || level != OverLevel.none
                              ? (level == OverLevel.none ? const Color(0xFFF1F3F4) : numberColor)
                              : ink)),
                ),
                if (!small)
                  Align(
                    alignment: const Alignment(0, 0.76),
                    child: Text(Texts.speedometerUnit,
                        style: TextStyle(
                            fontSize: math.max(10, dial * 0.07),
                            color: isDark ? const Color(0xFFBDC1C6) : neutralGrey)),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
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
