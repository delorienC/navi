import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../services/osm_notes_service.dart';
import '../services/speed_limit.dart';
import '../services/storage_service.dart';
import 'drive_notes.dart';
import 'time_window.dart';
import 'note_dispatcher.dart';
import 'note_settings.dart';
import 'road_report.dart';

/// Joins what the driver enters during the drive (limits, roadworks, closures)
/// with the dispatcher that sends it to OpenStreetMap, and keeps the settings.
class NoteCenter {
  /// Sending to OpenStreetMap is switched off for now (decided 2026-12-23):
  /// no question before the drive, no switches, nothing goes out.
  static bool enabled = false;

  final StorageService _storage;
  final DateTime Function() _now;
  final notes = DriveNotes();
  late final NoteDispatcher dispatcher;
  NoteSettings settings = const NoteSettings();
  DateTime _driveStart = DateTime.fromMillisecondsSinceEpoch(0);

  NoteCenter({
    required OsmNotesService service,
    required StorageService storage,
    required DateTime Function() now,
    required void Function() onChange,
  })  : _storage = storage,
        _now = now {
    dispatcher = NoteDispatcher(service: service, storage: storage, now: now, onChange: onChange);
  }

  Future<void> load() async {
    settings = await _storage.noteSettings();
    if (enabled) unawaited(dispatcher.flush()); // notes that waited for the network
  }

  Future<void> setSettings(NoteSettings s) async {
    settings = s;
    await _storage.setNoteSettings(s);
  }

  /// A new drive; [send] is the driver's permission for this drive.
  void startDrive({required bool send}) {
    notes.clear();
    dispatcher.newDrive(allowed: send && enabled);
    _driveStart = _now();
  }

  /// Sending is on for the running drive.
  bool get sending => dispatcher.allowed;

  /// The driver switches sending on or off during the drive; it counts at
  /// once. Returns how many waiting notes were dropped. A simulated drive
  /// never sends, so [canSwitch] is false there.
  int setSending(bool on, {required bool canSwitch}) {
    if (!canSwitch || !enabled) return 0;
    return dispatcher.setAllowed(on, current: [for (final n in notes.list) n.id]);
  }

  void endDrive() {
    dispatcher.endDrive();
    notes.clear();
  }

  void ownLimitSet(LatLng at, SpeedLimit own, SpeedLimit map, [TimeWindow? window]) {
    notes.addOwnLimit(at, own, map, _now(), window);
    dispatcher.sync(notes.list);
  }

  void ownLimitCleared() {
    notes.forgetLastSpeed();
    dispatcher.sync(notes.list);
  }

  void reportsChanged(Iterable<RoadReport> reports) {
    notes.syncReports(reports, since: _driveStart);
    dispatcher.sync(notes.list);
  }

  /// The driver said the roadworks [r] are gone.
  void roadworksGone(RoadReport r) {
    notes.addGone(r.id, r.announced, r.position, _now());
    dispatcher.sync(notes.list);
  }

  /// The driver took "Baustelle weg" back.
  void roadworksGoneUndone(String id) {
    notes.forgetGone(id);
    dispatcher.sync(notes.list);
  }

  /// Driving the new limit [kmh] replaced older entries.
  void limitReplaced(int kmh) {
    notes.markReplaced(kmh);
    dispatcher.sync(notes.list);
  }

  void reportRemoved(String id) {
    notes.forgetReport(id);
    dispatcher.sync(notes.list);
  }

  /// The driver took back a note that has not gone out yet.
  void undo(String id) => dispatcher.cancel(id);

  void dispose() => dispatcher.dispose();
}
