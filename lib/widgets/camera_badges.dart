import 'package:material_ui/material_ui.dart';

import '../logic/camera_notes.dart';
import '../logic/camera_watch.dart';
import '../texts_camera.dart';
import 'app_theme.dart';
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

/// As large as the microphone sign: the camera is running. Nothing while it is off.
class CameraSign extends StatelessWidget {
  const CameraSign({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CameraWatch.instance,
    builder: (context, _) => !CameraWatch.instance.running
        ? const SizedBox.shrink()
        : Semantics(
            label: CameraTexts.runs,
            excludeSemantics: true,
            child: Container(
              key: const ValueKey('camera-indicator'),
              width: MicStatus.size,
              height: MicStatus.size,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: stopButton,
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: const Icon(Icons.photo_camera, color: Colors.white, size: 22),
            ),
          ),
  );
}

/// Why the camera test does not run, in red under the microphone.
class CameraPill extends StatelessWidget {
  const CameraPill({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CameraWatch.instance,
    builder: (context, _) {
      final trouble = CameraWatch.instance.shownTrouble;
      if (trouble == null) return const SizedBox.shrink();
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

/// What the camera saw, for a few seconds at the bottom of the map. On purpose
/// no round sign: it must never be taken for the limit in force. It is not
/// operated and lets taps through. It stands between the round buttons of both sides.
class CameraCard extends StatelessWidget {
  final double left, right, bottom;
  const CameraCard({super.key, required this.left, required this.right, required this.bottom});

  @override
  Widget build(BuildContext context) => Positioned(
    left: left,
    right: right,
    bottom: bottom,
    child: IgnorePointer(
      child: ListenableBuilder(
        listenable: CameraWatch.instance,
        builder: (context, _) {
          final note = CameraWatch.instance.note;
          return note == null ? const SizedBox.shrink() : Center(heightFactor: 1, child: SeenCard(note));
        },
      ),
    ),
  );
}

class SeenCard extends StatelessWidget {
  final CameraNote note;
  const SeenCard(this.note, {super.key});

  @override
  Widget build(BuildContext context) {
    final (:kmh, :behind) = note;
    return Semantics(
      label: kmh == null ? CameraTexts.readingSemantics : CameraTexts.sawSemantics(kmh, behind),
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
                  [
                    kmh == null ? CameraTexts.reading : CameraTexts.saw(kmh),
                    if (behind != null) CameraTexts.behind(behind),
                  ].join('\n'),
                  maxLines: 3,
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
