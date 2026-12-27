import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/note_center.dart';
import '../logic/note_settings.dart';
import 'note_ask_dialog.dart';

/// Starts the navigation. If the driver wants to be asked, the question about
/// sending notes to OpenStreetMap comes first; the drive starts after the
/// answer. Without a question the saved answer counts, and without an answer
/// nothing is sent.
Future<void> startDrive(BuildContext context, NaviController c) async {
  if (!NoteCenter.enabled) return c.startNavigation();
  final s = c.noteSettings;
  var send = s.send;
  if (s.ask) {
    final answer = await askNoteSending(context);
    send = answer.send;
    if (answer.remember) {
      await c.setNoteSettings(NoteSettings(ask: false, send: answer.send));
    }
  }
  c.startNavigation(sendNotes: send);
}
