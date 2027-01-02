import 'package:material_ui/material_ui.dart';

import '../logic/camera_watch.dart';
import '../texts_camera.dart';
import 'camera_align_page.dart';
import 'camera_badges.dart';

/// The switch of the camera test in the sheet of the map view, and while it is
/// on the way to the page on which the camera is aligned.
class CameraSwitch extends StatelessWidget {
  final bool on;
  final ValueChanged<bool> onChanged;

  /// Whether all signs are told of, see CameraTold.
  final bool all;
  final ValueChanged<bool> onAll;

  /// The switch below that one.
  final Widget training;

  /// A line in the style of the sheet.
  final Widget Function(String text) note;
  const CameraSwitch({
    super.key,
    required this.on,
    required this.onChanged,
    required this.all,
    required this.onAll,
    required this.training,
    required this.note,
  });

  @override
  Widget build(BuildContext context) {
    final watch = CameraWatch.instance;
    if (!watch.available) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: watch,
      builder: (context, _) {
        final trouble = on ? watch.trouble : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(CameraTexts.title, semanticsLabel: CameraTexts.semantics),
              value: on,
              onChanged: (v) {
                onChanged(v);
                watch.switchTo(v);
              },
            ),
            note(CameraTexts.note),
            if (trouble != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    cameraTroubleText(trouble),
                    style: TextStyle(color: Theme.of(context).colorScheme.error, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            if (on) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 56)),
                onPressed: watch.standing ? () => CameraAlignPage.open(context) : null,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text(CameraTexts.align),
              ),
              if (!watch.standing) note(CameraTexts.onlyStanding),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(CameraTexts.allTitle),
                value: all,
                onChanged: onAll,
              ),
              note(CameraTexts.allNote),
              training,
            ],
          ],
        );
      },
    );
  }
}
