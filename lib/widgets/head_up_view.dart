import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/voice_cue.dart';
import '../models.dart';
import '../services/format.dart';
import '../services/instructions.dart';
import '../services/navigation_engine.dart';
import '../services/screen_service.dart';
import '../texts.dart';
import '../texts_guidance.dart';
import '../texts_offline.dart';
import '../texts_screen.dart';
import 'breathe.dart';
import 'cue_sign.dart';
import 'drive_hint_badge.dart';
import 'maneuver_icon.dart';
import 'palette.dart';
import 'speed_widgets.dart';

const _bright = Color(0xFF00E676);
const _soft = Color(0xFFA5D6B8);
const _warning = Color(0xFFFFB300);
const _buttonIcon = Color(0xFF8A8A8A);
const _buttonBackground = Color(0xFF1A1A1A);

/// Head-up view: the phone lies on the dashboard at night and the display is
/// reflected in the windscreen. The content is flipped top to bottom for that,
/// the buttons are not.
class HeadUpView extends StatefulWidget {
  final NavState? nav;
  final TravelMode mode;
  final double speed;

  /// Limit in km/h to show next to the speed; null shows nothing.
  final int? limit;
  final bool over;

  /// The sign the camera has just put in, beside the arrow; a limit stands in its own place.
  final VoiceCue? seen;

  /// The camera has just seen what holds already: a small tick beside the limit.
  final bool agrees;

  /// After full braking: the hazard symbol, red on black.
  final bool brakeHint;
  final bool gpsLost;
  final bool rerouting;

  /// A new route could not be fetched (no network).
  final bool offline;
  final bool showHint;
  final VoidCallback onHintSeen;
  final VoidCallback onClose;
  final ScreenService? screen;

  const HeadUpView({
    super.key,
    required this.nav,
    required this.mode,
    required this.speed,
    this.limit,
    this.over = false,
    this.seen,
    this.agrees = false,
    this.brakeHint = false,
    required this.gpsLost,
    required this.rerouting,
    this.offline = false,
    required this.showHint,
    required this.onHintSeen,
    required this.onClose,
    this.screen,
  });

  @override
  State<HeadUpView> createState() => _HeadUpViewState();
}

class _HeadUpViewState extends State<HeadUpView> {
  late final ScreenService _screen = widget.screen ?? ScreenService();
  late final AppLifecycleListener _lifecycle;
  Timer? _dimTimer;
  bool _mirrored = true;
  bool _dimmed = false;

  @override
  void initState() {
    super.initState();
    _screen.enterHeadUp();
    _lifecycle = AppLifecycleListener(onResume: _screen.enterHeadUp, onInactive: _screen.leaveHeadUp);
    _startDimTimer();
  }

  @override
  void dispose() {
    _dimTimer?.cancel();
    _lifecycle.dispose();
    _screen.leaveHeadUp();
    super.dispose();
  }

  void _startDimTimer() {
    _dimTimer?.cancel();
    _dimTimer = Timer(const Duration(seconds: 5), () => setState(() => _dimmed = true));
  }

  void _wakeButtons() {
    setState(() => _dimmed = false);
    _startDimTimer();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onClose();
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => _wakeButtons(),
        child: Material(
          color: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 88),
                    child: Transform.flip(key: const ValueKey('head-up-content'), flipY: _mirrored, child: _content()),
                  ),
                ),
                Positioned(left: 24, bottom: 24, child: _button(Icons.close, Texts.close, widget.onClose)),
                Positioned(
                  right: 24,
                  bottom: 24,
                  child: _button(
                    Icons.swap_vert,
                    _mirrored ? ScreenTexts.showNormal : ScreenTexts.mirror,
                    () => setState(() => _mirrored = !_mirrored),
                  ),
                ),
                if (widget.showHint) Center(child: SingleChildScrollView(child: _hint())),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final nav = widget.nav;
    if (nav != null && nav.arrived) return _status(Icons.flag, GuidanceTexts.arrived, _bright);
    if (widget.gpsLost) return _status(Icons.gps_off, Texts.noGps, _warning);
    if (nav == null) return _status(Icons.gps_not_fixed, ScreenTexts.waitingForGps, _warning);
    if (widget.rerouting || nav.offRoute) {
      return widget.offline && !widget.rerouting
          ? _status(Icons.cloud_off, OfflineTexts.noReroute, _warning)
          : _status(Icons.sync, OfflineTexts.rerouting, _warning);
    }
    final guidance = _Guidance(
      nav: nav,
      mode: widget.mode,
      speed: widget.speed,
      limit: widget.limit,
      over: widget.over,
      seen: widget.seen,
      agrees: widget.agrees,
    );
    if (!widget.brakeHint) return guidance;
    return Stack(
      children: [
        guidance,
        Align(
          alignment: Alignment.topCenter,
          child: Semantics(
            liveRegion: true,
            label: Texts.brakeHintLabel,
            child: Breathe(active: true, low: 0.5, child: HazardSymbol(size: 96, color: hazardRed)),
          ),
        ),
      ],
    );
  }

  Widget _status(IconData icon, String text, Color color) {
    return Column(
      children: [
        Expanded(
          flex: 3,
          child: FittedBox(child: Icon(icon, color: color)),
        ),
        Expanded(flex: 2, child: _Line(text, size: 48, color: color, maxLines: 2)),
      ],
    );
  }

  Widget _button(IconData icon, String tooltip, VoidCallback onPressed) {
    return AnimatedOpacity(
      opacity: _dimmed ? 0.3 : 1,
      duration: const Duration(milliseconds: 300),
      child: IconButton(
        icon: Icon(icon),
        tooltip: tooltip,
        onPressed: onPressed,
        color: _buttonIcon,
        style: IconButton.styleFrom(backgroundColor: _buttonBackground, fixedSize: const Size(56, 56)),
      ),
    );
  }

  Widget _hint() {
    return Container(
      margin: const EdgeInsets.all(24),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: _buttonBackground, borderRadius: BorderRadius.circular(16)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            ScreenTexts.headUpHint,
            textAlign: TextAlign.center,
            style: TextStyle(color: _soft, fontSize: 22),
          ),
          TextButton(
            onPressed: widget.onHintSeen,
            child: const Text(ScreenTexts.understood, style: TextStyle(color: _bright, fontSize: 22)),
          ),
        ],
      ),
    );
  }
}

/// Arrow, distance, road, speed and arrival, side by side in landscape.
class _Guidance extends StatelessWidget {
  final NavState nav;
  final TravelMode mode;
  final double speed;
  final int? limit;
  final bool over;
  final VoiceCue? seen;
  final bool agrees;

  const _Guidance({
    required this.nav,
    required this.mode,
    required this.speed,
    required this.limit,
    required this.over,
    required this.seen,
    required this.agrees,
  });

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
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: CueSign(seen, 96, key: const ValueKey('head-up-seen')),
                ),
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
