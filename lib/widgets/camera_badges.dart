import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/camera_notes.dart';
import '../logic/camera_sight.dart';
import '../logic/camera_watch.dart';
import '../logic/seen_signs.dart';
import '../logic/voice_cue.dart';
import '../services/sign_reader/seen_sign.dart';
import '../services/sign_reader/sign_reader.dart' show Seen;
import '../texts_camera.dart';
import 'app_theme.dart';
import 'camera_align_page.dart';
import 'mic_banner.dart';
import 'mic_status.dart';
import 'palette.dart';
import 'sign_list_layout.dart';
import 'test_log_entry.dart';

/// What stands beside the microphone sign: "TEST" and the camera.
class DriveBadges extends StatelessWidget {
  const DriveBadges({super.key});

  @override
  Widget build(BuildContext context) =>
      const Row(mainAxisSize: MainAxisSize.min, children: [TestLogPill(), CameraSign()]);
}

/// The sign of the camera on the drive: it looks as large as the microphone sign and
/// takes a tap on [target] dp. A tap aligns the camera, but only while the car stands.
class CameraSign extends StatefulWidget {
  const CameraSign({super.key});

  /// Width and height that take the tap.
  static const target = 56.0;

  /// How long it says that aligning waits until the car stands.
  static const laterFor = Duration(seconds: 3);

  @override
  State<CameraSign> createState() => _CameraSignState();
}

class _CameraSignState extends State<CameraSign> {
  final _later = OverlayPortalController();
  final _anchor = LayerLink();
  Timer? _gone;

  @override
  void dispose() {
    _gone?.cancel();
    super.dispose();
  }

  void _tap() {
    if (CameraWatch.instance.standing) {
      CameraAlignPage.open(context);
      return;
    }
    _later.show();
    _gone?.cancel();
    _gone = Timer(CameraSign.laterFor, _later.hide);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CameraWatch.instance,
    builder: (context, _) {
      final watch = CameraWatch.instance;
      if (!watch.running) return const SizedBox.shrink();
      final state = watch.state;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: CompositedTransformTarget(
          link: _anchor,
          child: OverlayPortal(
            controller: _later,
            overlayChildBuilder: _pill,
            child: Semantics(
              button: true,
              liveRegion: state != CameraState.runs && state != CameraState.reading,
              label: CameraTexts.signSemantics(cameraStateText(state, watch.agrees)),
              onTap: _tap,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _tap,
                child: SizedBox.square(
                  dimension: CameraSign.target,
                  child: Center(child: CameraBadge(state, size: MicStatus.size)),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _pill(BuildContext context) => Positioned(
    top: 0,
    left: 0,
    child: CompositedTransformFollower(
      link: _anchor,
      targetAnchor: Alignment.bottomRight,
      followerAnchor: Alignment.topRight,
      child: const MicPill(icon: Icons.photo_camera, text: CameraTexts.alignLater, color: stopButton),
    ),
  );
}

/// What a screen reader is told about the camera in [state]; [agrees]: what it saw again.
String cameraStateText(CameraState state, Seen? agrees) => switch (state) {
  CameraState.agrees => CameraTexts.agrees(agrees == null ? '' : '${agrees.kmh ?? seenName(agrees)}'),
  CameraState.reading => CameraTexts.checking,
  CameraState.unread => CameraTexts.unread,
  CameraState.poor => CameraTexts.poor,
  CameraState.runs => CameraTexts.runs,
};

/// The round picture of a [state] of the camera. It changes softly and never blinks.
class CameraBadge extends StatelessWidget {
  final CameraState state;
  final double size;
  const CameraBadge(this.state, {super.key, required this.size});

  static const _soft = Duration(milliseconds: 200);

  @override
  Widget build(BuildContext context) {
    final (fill, ring, width) = switch (state) {
      CameraState.agrees => (navGreen, Colors.white, 3.0),
      CameraState.unread => (warnAmber, warnAmber, 3.0),
      CameraState.poor => (stopButton, warnAmber, 4.0),
      CameraState.reading || CameraState.runs => (stopButton, Colors.white, 3.0),
    };
    final icon = size * .55;
    return AnimatedContainer(
      key: const ValueKey('camera-indicator'),
      duration: _soft,
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: Border.all(color: ring, width: width),
      ),
      child: AnimatedSwitcher(
        duration: _soft,
        child: KeyedSubtree(
          key: ValueKey(state),
          child: switch (state) {
            CameraState.unread => Text(
              '?',
              textScaler: TextScaler.noScaling,
              style: TextStyle(color: Colors.black, fontSize: icon, height: 1, fontWeight: FontWeight.w900),
            ),
            CameraState.agrees => Icon(Icons.check, color: Colors.white, size: icon),
            CameraState.reading => Icon(Icons.hourglass_top, color: Colors.white, size: icon),
            CameraState.poor => Icon(Icons.visibility_off, color: Colors.white, size: icon),
            CameraState.runs => Icon(Icons.photo_camera, color: Colors.white, size: icon),
          },
        ),
      ),
    );
  }
}

/// The picture of a sign the camera saw, as that of an input.
VoiceCue cueOfSeen(Seen what) => switch (what) {
  (kmh: final kmh?, sign: _) => VoiceCue(0, CueKind.limit, kmh),
  (kmh: _, sign: SeenSign.roadworks) => const VoiceCue(0, CueKind.roadworks),
  (kmh: _, sign: final sign?) when kindOf(sign) != null => VoiceCue(0, CueKind.sign, null, kindOf(sign)),
  _ => const VoiceCue(0, CueKind.liftLimit),
};

/// Why the camera does not run, in red under the microphone.
class CameraPill extends StatelessWidget {
  const CameraPill({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CameraWatch.instance,
    builder: (context, _) {
      final trouble = CameraWatch.instance.shownTrouble;
      // A phone without the camera test hears nothing of it.
      if (trouble == null || !CameraWatch.instance.available) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: MicPill(
          icon: Icons.no_photography,
          text: cameraTroubleText(trouble),
          color: hazardRed,
          onTap: CameraWatch.instance.dismissTrouble,
        ),
      );
    },
  );
}

String cameraTroubleText(CameraTrouble t) => switch (t) {
  CameraTrouble.denied => CameraTexts.denied,
  CameraTrouble.failed => CameraTexts.failed,
};

/// What the camera sees while it is aligned. On purpose no round sign: nothing is put in.
class SeenCard extends StatelessWidget {
  final CameraNote note;
  const SeenCard(this.note, {super.key});

  @override
  Widget build(BuildContext context) {
    final what = note.what;
    return Semantics(
      label: what == null ? CameraTexts.readingSemantics : CameraTexts.sawSemantics(seenName(what)),
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('camera-card'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: context.panelColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: context.lineColor),
          boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_camera, size: 20, color: context.softTextColor),
            const SizedBox(width: 8),
            Flexible(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: maxSignTextScale,
                child: Text(
                  what == null ? CameraTexts.reading : CameraTexts.saw(seenName(what)),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: context.textColor),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
