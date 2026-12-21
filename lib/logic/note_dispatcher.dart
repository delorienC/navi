// ignore_for_file: prefer_initializing_formals
import 'dart:async';


import '../services/geo_math.dart';
import '../services/osm_notes_service.dart';
import '../services/storage_service.dart';
import 'drive_notes.dart';
import 'note_queue.dart';
import 'note_text.dart';

class _Pending {
  final DriveNote note;
  final String body;
  final Timer timer;
  _Pending(this.note, this.body, this.timer);
}

/// Sends the notes of the drive to OpenStreetMap as they arise, but only if
/// the driver allowed it for this drive. A note goes out when it has stood for
/// [delay] without being taken back. If there is no network it waits in a
/// queue on the phone and is tried again, for at most [maxAge].
class NoteDispatcher {
  final OsmNotesService _service;
  final StorageService _storage;
  final DateTime Function() _now;
  final void Function() _onChange;
  final Duration delay;
  final Duration maxAge;
  final Duration retryEvery;

  /// The driver allowed sending for this drive.
  bool allowed = false;

  /// Told when a note was scheduled for sending (to show the hint with "undo").
  void Function(DriveNote note)? onScheduled;

  final _pending = <String, _Pending>{};
  final _detached = <_Pending>[]; // of a drive that ended; they still go out
  final _sentIds = <String>{};
  final _sent = <DriveNote>[];
  final _undone = <String>{};
  List<QueuedNote> _queue = [];
  Timer? _retry;
  bool _flushing = false;
  bool _disposed = false;

  NoteDispatcher({
    required OsmNotesService service,
    required StorageService storage,
    required DateTime Function() now,
    void Function()? onChange,
    this.delay = const Duration(seconds: 30),
    this.maxAge = const Duration(hours: 24),
    this.retryEvery = const Duration(minutes: 2),
  })  : _service = service,
        _storage = storage,
        _now = now,
        _onChange = onChange ?? (() {});

  /// Notes waiting for the network.
  int get queued => _queue.length;

  /// Notes that will go out unless taken back.
  int get pending => _pending.length + _detached.length;

  /// A new drive: what was sent or taken back on the last one is forgotten.
  void newDrive({required bool allowed}) {
    this.allowed = allowed;
    _sentIds.clear();
    _sent.clear();
    _undone.clear();
  }

  /// The driver switches sending on or off during the drive. Off: what waits
  /// out its pause is dropped, and returns how many; notes that arise while it
  /// is off are never sent, not even when it is switched on again.
  int setAllowed(bool on, {Iterable<String> current = const []}) {
    if (on == allowed) return 0;
    allowed = on;
    var dropped = 0;
    if (!on) {
      dropped = _pending.length;
      _undone.addAll(_pending.keys);
      for (final p in _pending.values) {
        p.timer.cancel();
      }
      _pending.clear();
    } else {
      _undone.addAll(current);
    }
    _onChange();
    return dropped;
  }

  /// The drive ended: what is scheduled still goes out.
  void endDrive() {
    _detached.addAll(_pending.values);
    _pending.clear();
    allowed = false;
  }

  /// Takes up the list of the drive: new places are scheduled, places that are
  /// no longer on the list (taken back) are not sent.
  void sync(List<DriveNote> list) {
    final ids = {for (final n in list) n.id};
    for (final id in _pending.keys.where((id) => !ids.contains(id)).toList()) {
      _pending.remove(id)?.timer.cancel();
    }
    if (!allowed) return;
    for (final n in list) {
      if (_done(n)) continue;
      final body = noteBody(n);
      if (_pending[n.id]?.body == body) continue;
      final fresh = !_pending.containsKey(n.id);
      _pending.remove(n.id)?.timer.cancel();
      _pending[n.id] = _Pending(n, body, Timer(delay, () => _fire(n.id)));
      if (fresh) onScheduled?.call(n);
    }
    _onChange();
  }

  bool _done(DriveNote n) =>
      _undone.contains(n.id) ||
      _sentIds.contains(n.id) ||
      _sent.any((s) => s.kind == n.kind && distanceMeters(s.position, n.position) < noteSamePlace) ||
      _queue.any((q) => q.samePlaceAs(n.kind, n.position));

  /// The driver took the note back ("undo"): it is not sent.
  void cancel(String id) {
    _undone.add(id);
    _pending.remove(id)?.timer.cancel();
    final d = _detached.where((p) => p.note.id == id).toList();
    for (final p in d) {
      p.timer.cancel();
      _detached.remove(p);
    }
    _onChange();
  }

  Future<void> _fire(String id) async {
    final p = _pending.remove(id) ?? _detached.where((d) => d.note.id == id).firstOrNull;
    if (p == null) return;
    _detached.remove(p);
    final n = p.note;
    _sentIds.add(n.id);
    _sent.add(n);
    final res = await _service.send(n.position.latitude, n.position.longitude, p.body);
    if (res.failure == NoteFailure.rejected) return; // the server will not take it: never again
    if (!res.ok) {
      await _enqueue(QueuedNote(kind: n.kind, position: n.position, text: p.body, queuedAt: _now()));
    } else if (_queue.isNotEmpty) {
      unawaited(flush()); // the network works: try the waiting ones too
    }
    _onChange();
  }

  Future<void> _enqueue(QueuedNote q) async {
    await _load();
    if (!_queue.any((e) => e.samePlaceAs(q.kind, q.position))) _queue.add(q);
    await _save();
    _scheduleRetry();
  }

  Future<void> _load() async {
    if (_queueLoaded) return;
    _queueLoaded = true;
    _queue = [for (final r in await _storage.noteQueue()) ?QueuedNote.decode(r)];
  }

  bool _queueLoaded = false;

  Future<void> _save() => _storage.setNoteQueue([for (final q in _queue) q.encode()]);

  void _scheduleRetry() {
    _retry?.cancel();
    _retry = null;
    if (_queue.isEmpty || _disposed) return;
    _retry = Timer(retryEvery, flush);
  }

  /// Tries the waiting notes: sent and rejected ones leave the queue, so do
  /// those older than [maxAge]; the others stay for the next try.
  Future<void> flush() async {
    if (_flushing || _disposed) return;
    _flushing = true;
    try {
      await _load();
      final keep = <QueuedNote>[];
      for (final q in List.of(_queue)) {
        if (_now().difference(q.queuedAt) > maxAge) continue;
        final res = await _service.send(q.position.latitude, q.position.longitude, q.text);
        if (!res.ok && res.failure != NoteFailure.rejected) keep.add(q);
      }
      _queue = keep;
      await _save();
      _scheduleRetry();
    } finally {
      _flushing = false;
    }
    if (!_disposed) _onChange();
  }

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    for (final p in [..._pending.values, ..._detached]) {
      p.timer.cancel();
    }
    _pending.clear();
    _detached.clear();
  }
}
