import '../texts.dart';
import 'drive_notes.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _clock(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// The time in the text for OpenStreetMap, e.g. 2026-12-21 14:05.
String noteStamp(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)} ${_clock(t)}';

/// What the row on the list says (Diana's wording).
String noteRowText(DriveNote n) {
  switch (n.kind) {
    case NoteKind.speed:
      final map = n.mapKmh == null ? Texts.osmRowSpeedMapNone : '${n.mapKmh}';
      return Texts.osmRowSpeed(n.ownKmh!, map);
    case NoteKind.closure:
      return Texts.osmRowClosure;
    case NoteKind.roadworks:
      final k = n.kmh;
      if (n.ended) {
        return k == null ? Texts.osmRowRoadworksEndedNoLimit : Texts.osmRowRoadworksEnded('$k');
      }
      return k == null ? Texts.osmRowRoadworksNoLimit : Texts.osmRowRoadworks('$k');
  }
}

/// The line under the row. No street name is known, so the place is "on the map".
String notePlaceText(DriveNote n) => Texts.osmPlaceUnknown(_clock(n.time));

/// The text of the public note: Diana's wording, only what the driver entered.
String noteBody(DriveNote n) {
  final time = noteStamp(n.time);
  switch (n.kind) {
    case NoteKind.speed:
      final map = n.mapKmh == null ? Texts.osmNoteMapNone : '${n.mapKmh}';
      return Texts.osmNoteSpeed(n.ownKmh!, map, time);
    case NoteKind.closure:
      return Texts.osmNoteClosure(time);
    case NoteKind.roadworks:
      final k = n.kmh?.toString();
      return n.ended ? Texts.osmNoteRoadworksEnded(k, time) : Texts.osmNoteRoadworks(k, time);
  }
}
