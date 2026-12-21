import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import 'note_list_page.dart';

/// Opens the list after the drive if it may be shown now (the drive is over
/// and the car stands). Does nothing, and shows nothing, if the list is empty.
void showNoteListIfReady(BuildContext context, NaviController c) {
  final notes = c.prompt.take();
  if (notes == null) return;
  Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => NoteListPage(send: c.noteSend(notes)),
  ));
}
