import 'package:flutter/foundation.dart';

import '../services/osm_notes_service.dart';
import '../services/storage_service.dart';
import 'drive_notes.dart';
import 'note_text.dart';

enum SendPhase { choosing, sending, done, failed, partial }

/// The state of the list after the drive: which places are ticked, and what
/// became of sending them. Nothing is sent before [send] is called, and it is
/// only called by a tap of the driver.
class NoteSend extends ChangeNotifier {
  final OsmNotesService _service;
  final StorageService _storage;

  /// The places still on the list (sent ones go).
  final List<DriveNote> notes;
  final selected = <String>{};

  /// The places the last try did not send.
  final unsent = <String>{};

  SendPhase phase = SendPhase.choosing;
  NoteFailure? failure;

  /// Result of the last try, for "n of m sent".
  int okCount = 0;
  int tried = 0;

  /// How many places were sent in all, and the number of one of the notes.
  int sentTotal = 0;
  int? noteId;
  bool _disposed = false;

  NoteSend(List<DriveNote> notes, {required OsmNotesService service, required StorageService storage})
      : notes = List.of(notes),
        _service = service, // ignore: prefer_initializing_formals
        _storage = storage; // ignore: prefer_initializing_formals

  bool get busy => phase == SendPhase.sending;
  bool get canSend => selected.isNotEmpty && !busy;

  void toggle(String id) {
    if (busy) return;
    selected.contains(id) ? selected.remove(id) : selected.add(id);
    notifyListeners();
  }

  /// True until the driver has answered the question before the first send.
  Future<bool> needsConfirm() async => !await _storage.osmConfirmSeen();

  Future<void> confirmAnswered() => _storage.setOsmConfirmSeen();

  /// Sends the ticked places, one note each, one after the other.
  Future<void> send() async {
    if (!canSend) return;
    phase = SendPhase.sending;
    unsent.clear();
    failure = null;
    final todo = [for (final n in notes) if (selected.contains(n.id)) n];
    tried = todo.length;
    okCount = 0;
    notifyListeners();
    for (final n in todo) {
      final res = await _service.send(n.position.latitude, n.position.longitude, noteBody(n));
      if (res.ok) {
        okCount++;
        noteId ??= res.id;
        notes.remove(n);
        selected.remove(n.id);
      } else {
        failure ??= res.failure;
        unsent.add(n.id);
      }
    }
    sentTotal += okCount;
    phase = okCount == 0
        ? SendPhase.failed
        : unsent.isEmpty
            ? SendPhase.done
            : SendPhase.partial;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
