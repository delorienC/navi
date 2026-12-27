import 'package:material_ui/material_ui.dart';

import '../logic/drive_notes.dart';
import '../logic/navi_controller.dart';
import '../texts.dart';

/// A note will go to OpenStreetMap in 30 seconds; "undo" holds it back.
void showNoteScheduled(BuildContext context, NaviController c, DriveNote note) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: const Text(Texts.osmPendingHint),
        duration: const Duration(seconds: 6),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.of(context).size.height * 0.25),
        action: SnackBarAction(label: Texts.detourUndo, onPressed: () => c.noteCenter.undo(note.id)),
      ),
    );
}
