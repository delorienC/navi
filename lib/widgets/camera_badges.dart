import 'package:material_ui/material_ui.dart';

import '../logic/camera_notes.dart';
import '../logic/camera_watch.dart';
import '../logic/seen_signs.dart';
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

/// As large as the microphone sign: the camera is running. Green with a tick for a moment
/// when it saw what holds already. Nothing while it is off.
class CameraSign extends StatelessWidget {
  const CameraSign({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: CameraWatch.instance,
    builder: (context, _) {
      if (!CameraWatch.instance.running) return const SizedBox.shrink();
      final agrees = CameraWatch.instance.agrees;
      return Semantics(
        liveRegion: agrees != null,
        label: agrees == null ? CameraTexts.runs : CameraTexts.agrees('${agrees.kmh ?? seenName(agrees)}'),
        excludeSemantics: true,
        child: AnimatedContainer(
          key: const ValueKey('camera-indicator'),
          duration: const Duration(milliseconds: 200),
          width: MicStatus.size,
          height: MicStatus.size,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: agrees == null ? stopButton : navGreen,
            border: Border.all(color: Colors.white, width: 3),
          ),
          child: Icon(agrees == null ? Icons.photo_camera : Icons.check, color: Colors.white, size: 22),
        ),
      );
    },
  );
}

/// Why the camera does not run, in red under the microphone.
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
