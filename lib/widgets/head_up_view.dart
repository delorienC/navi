import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/camera_sight.dart';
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
import 'camera_badges.dart';
import 'cue_sign.dart';
import 'drive_hint_badge.dart';
import 'maneuver_icon.dart';
import 'palette.dart';
import 'speed_widgets.dart';

part 'head_up_guidance.dart';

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

  /// The sign the camera asks about, beside the arrow with a "?"; also a limit.
  final VoiceCue? asked;

  /// What the sign of the camera shows, top left; null while no camera runs.
  final CameraState? camera;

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
    this.asked,
    this.camera,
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
                    child: Transform.flip(
                      key: const ValueKey('head-up-content'),
                      flipY: _mirrored,
                      child: _withCamera(_content()),
                    ),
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

  /// [content] with the sign of the camera in its corner: mirrored with it, not to be tapped.
  Widget _withCamera(Widget content) {
    final camera = widget.camera;
    if (camera == null) return content;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(child: content),
        Positioned(
          left: -16,
          top: 0,
          child: Semantics(
            label: cameraStateText(camera, null),
            excludeSemantics: true,
            child: CameraBadge(camera, size: 32),
          ),
        ),
      ],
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
    if (nav.waiting) return _status(Icons.directions_car, GuidanceTexts.firstToStreet, _bright);
    final guidance = _Guidance(
      nav: nav,
      mode: widget.mode,
      speed: widget.speed,
      limit: widget.limit,
      over: widget.over,
      seen: widget.asked ?? widget.seen,
      asks: widget.asked != null,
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
