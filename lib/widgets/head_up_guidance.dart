part of 'head_up_view.dart';

/// Arrow, distance, road, speed and arrival, side by side in landscape.
class _Guidance extends StatelessWidget {
  final NavState nav;
  final TravelMode mode;
  final double speed;
  final int? limit;
  final bool over;
  final VoiceCue? seen;
  final bool agrees;

  /// [seen] is not put in: it is asked about.
  final bool asks;

  const _Guidance({
    required this.nav,
    required this.mode,
    required this.speed,
    required this.limit,
    required this.over,
    required this.seen,
    required this.asks,
    required this.agrees,
  });

  Widget _sign(VoiceCue cue) {
    // A limit sign fills the room it gets: it needs a fixed one inside the FittedBox.
    final sign = SizedBox.square(key: const ValueKey('head-up-seen'), dimension: 96, child: CueSign(cue, 96));
    if (!asks) return sign;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        sign,
        const Positioned(
          right: -8,
          top: -8,
          child: CircleAvatar(
            key: ValueKey('head-up-asks'),
            radius: 20,
            backgroundColor: warnAmber,
            child: Text(
              '?',
              textScaler: TextScaler.noScaling,
              style: TextStyle(color: Colors.black, fontSize: 28, height: 1, fontWeight: FontWeight.w900),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final step = nav.nextStep;
    final eta = DateTime.now().add(Duration(seconds: nav.remainingDuration.round()));
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;

    final way = FittedBox(child: ManeuverIcon(nav.quietNext ? null : step?.maneuver, size: 48, color: _bright));
    final seen = this.seen;
    final arrow = seen == null
        ? way
        : Row(
            children: [
              Expanded(child: SizedBox.expand(child: way)),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(fit: BoxFit.scaleDown, child: _sign(seen)),
              ),
            ],
          );
    final lines = [
      Expanded(
        flex: 20,
        child: nav.quietNext
            ? const SizedBox.shrink() // no distance to a turn that is not shown
            : _Line(formatDistance(nav.distanceToNext), size: landscape ? 88 : 96, bold: true),
      ),
      Expanded(
        flex: 15,
        child: _Line(
          nav.quietNext ? OfflineTexts.keepGoing : nextInstruction(step, mode: mode),
          size: landscape ? 28 : 32,
          color: _soft,
          maxLines: 2,
        ),
      ),
      Expanded(
        flex: 12,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Breathe(
                active: over,
                low: 0.5,
                child: _Line(
                  ScreenTexts.kmh((speed * 3.6).round()),
                  size: landscape ? 56 : 64,
                  color: over ? _warning : _bright,
                ),
              ),
            ),
            if (limit != null) ...[
              const SizedBox(width: 16),
              Flexible(
                child: FittedBox(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SpeedLimitSign(kmh: limit!, size: landscape ? 64 : 72),
                      if (agrees)
                        const Positioned(
                          right: -10,
                          top: -10,
                          child: CircleAvatar(
                            key: ValueKey('head-up-agrees'),
                            radius: 14,
                            backgroundColor: Colors.black,
                            child: Icon(Icons.check, color: _bright, size: 26),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      Expanded(
        flex: 8,
        child: _Line(
          '${formatDuration(nav.remainingDuration)} · ${ScreenTexts.arrivalAt(formatClock(eta))}',
          size: landscape ? 22 : 24,
          color: _soft,
        ),
      ),
    ];

    if (landscape) {
      return Row(
        children: [
          Expanded(flex: 45, child: SizedBox.expand(child: arrow)),
          const SizedBox(width: 24),
          Expanded(flex: 55, child: Column(children: lines)),
        ],
      );
    }
    return Column(
      children: [
        Expanded(flex: 40, child: arrow),
        ...lines,
      ],
    );
  }
}

/// Text that shrinks instead of running over the edge. The system text size is
/// ignored on purpose: the sizes are already made for reading at a glance.
class _Line extends StatelessWidget {
  final String text;
  final double size;
  final Color color;
  final bool bold;
  final int maxLines;

  const _Line(this.text, {required this.size, this.color = _bright, this.bold = false, this.maxLines = 1});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, box) => FittedBox(
        fit: BoxFit.scaleDown,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxLines > 1 ? box.maxWidth : double.infinity),
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling,
            style: TextStyle(color: color, fontSize: size, fontWeight: bold ? FontWeight.w700 : FontWeight.w500),
          ),
        ),
      ),
    );
  }
}
