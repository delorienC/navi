import '../texts.dart';
import 'drive_notes.dart';
import 'time_window.dart';

String _two(int n) => n.toString().padLeft(2, '0');


/// The time in the text for OpenStreetMap, e.g. 2026-12-21 14:05.
String noteStamp(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}';

/// The text of the public note: Diana's wording, only what the driver entered.
String noteBody(DriveNote n) {
  final time = noteStamp(n.time);
  switch (n.kind) {
    case NoteKind.speed:
      final map = n.mapKmh == null ? Texts.osmNoteMapNone : '${n.mapKmh}';
      final w = n.window;
      return w == null
          ? (n.replaced ? Texts.osmNoteSpeedChanged(n.ownKmh!, map, time) : Texts.osmNoteSpeed(n.ownKmh!, map, time))
          : Texts.osmNoteSpeedTimed(n.ownKmh!, map, TimeWindow.hm(w.from), TimeWindow.hm(w.to), time);
    case NoteKind.roadworksGone:
      return Texts.osmNoteRoadworksGone(time);
    case NoteKind.closure:
      return Texts.osmNoteClosure(time);
    case NoteKind.roadworks:
      final k = n.kmh?.toString();
      return n.ended ? Texts.osmNoteRoadworksEnded(k, time) : Texts.osmNoteRoadworks(k, time);
  }
}
