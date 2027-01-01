import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../services/sign_pictures.dart';
import '../services/storage_service.dart';
import 'trip_entry.dart';

export 'trip_entry.dart';

/// The inputs of the drive that the driver has not checked yet, for the page
/// "Schilder prüfen". They survive a restart.
class TripInputs extends ChangeNotifier {
  static const _maxEntries = 200;

  /// A picture nobody has looked at goes after this time.
  static const keepPictures = Duration(days: 7);

  final StorageService _storage;
  final DateTime Function() _now;

  /// The small pictures of the signs the camera has read.
  final SignPictures pictures;
  var _pictured = <String>{};
  var _entries = <TripEntry>[];
  int _nextId = 0;
  Future<void> _saving = Future.value();
  late final Future<void> loaded = _load();
  bool _disposed = false;

  /// A drive has ended with inputs open: ask to check them.
  bool asking = false;

  /// The page was asked for (menu).
  bool wanted = false;

  TripInputs({required StorageService storage, SignPictures? pictures, DateTime Function()? now})
    : _storage = storage, // ignore: prefer_initializing_formals
      pictures = pictures ?? SignPictures(),
      _now = now ?? DateTime.now {
    unawaited(loaded);
  }

  DateTime get clock => _now();

  List<TripEntry> get entries => List.unmodifiable(_entries);

  Future<void> _load() async {
    final stored = [for (final r in await _storage.tripInputs()) ?TripEntry.decode(r)];
    // Inputs made while loading stay; their ids move behind the stored ones.
    var next = stored.fold(0, (m, e) => e.id >= m ? e.id + 1 : m);
    _entries = [...stored, for (final e in _entries) e.copyWith(id: next++)];
    _nextId = next;
    _pictured = _named;
    final old = _entries.any(_outdated);
    // Also those left behind when Navi was closed in the middle.
    unawaited(pictures.keepOnly(_pictured));
    old ? _store() : _changed();
  }

  Set<String> get _named => {for (final e in _entries) ?e.picture};

  bool _outdated(TripEntry e) => e.picture != null && _now().difference(e.when) >= keepPictures;

  /// The picture of an entry goes with it, whatever took it away; so do old ones.
  void _tidyPictures() {
    for (final (i, e) in _entries.indexed) {
      if (_outdated(e)) _entries[i] = e.copyWith(noPicture: true);
    }
    final named = _named;
    for (final name in _pictured.difference(named)) {
      unawaited(pictures.delete(name));
    }
    _pictured = named;
  }

  /// Navi was opened again, perhaps after days.
  void dropOldPictures() {
    if (_entries.any(_outdated)) _store();
  }

  /// Entries of [where] keep no picture: what they tell of was taken back.
  void dropPictures(bool Function(TripEntry e) where) {
    if (!_entries.any((e) => e.picture != null && where(e))) return;
    _entries = [for (final e in _entries) where(e) ? e.copyWith(noPicture: true) : e];
    _store();
  }

  String? _hearing;
  Uint8List? _seeing;
  bool _tapping = false;

  /// The sentence being carried out; null after a tap.
  String? get heardNow => _hearing;

  /// Inputs made while [run] runs come from the sentence [heard], or from the camera, with
  /// the [picture] of the sign.
  Future<void> heardFrom(String heard, FutureOr<void> Function() run, {Uint8List? picture}) async {
    final before = _hearing, seen = _seeing;
    _hearing = heard;
    _seeing = picture;
    try {
      await run();
    } finally {
      _hearing = before;
      _seeing = seen;
    }
  }

  /// Inputs made by [run] come from a tap.
  T tappedIn<T>(T Function() run) {
    _tapping = true;
    try {
      return run();
    } finally {
      _tapping = false;
    }
  }

  /// Something with a command word was heard and not understood, at [at].
  void unclear(String heard, LatLng at, double? bearing, DateTime when) =>
      add(TripKind.unclear, at, bearing, heard: heard, when: when);

  void add(
    TripKind kind,
    LatLng at,
    double? bearing, {
    String? ref,
    int? sign,
    bool townStart = false,
    String? heard,
    DateTime? when,
    List<String> saved = const [],
    Uint8List? picture,
  }) {
    final shot = picture ?? _seeing, name = shot == null ? null : pictures.save(shot);
    if (name != null) _pictured.add(name);
    _entries.add(
      TripEntry(
        id: _nextId++,
        kind: kind,
        at: at,
        bearing: bearing,
        when: when ?? _now(),
        ref: ref,
        sign: sign,
        townStart: townStart,
        heard: heard ?? _hearing,
        tapped: _tapping,
        saved: saved,
        picture: name,
      ),
    );
    if (_entries.length > _maxEntries) _entries.removeAt(0);
    _store();
  }

  /// Puts [e] in the place of the entry with its id, or at the end.
  void put(TripEntry e) {
    // Brought back: its picture is deleted already.
    if (!_pictured.contains(e.picture)) e = e.copyWith(noPicture: true);
    final i = _entries.indexWhere((x) => x.id == e.id);
    i < 0 ? _entries.add(e) : _entries[i] = e;
    _store();
  }

  void drop(int id) {
    _entries.removeWhere((e) => e.id == id);
    _store();
  }

  /// The checked entries are done with: the page was closed.
  void dropChecked() {
    if (!_entries.any((e) => e.checked)) return;
    _entries.removeWhere((e) => e.checked);
    _store();
  }

  /// All entries go, with their pictures.
  Future<void> forgetAll() async {
    await loaded;
    _entries.clear();
    asking = false;
    _store();
    await _saving;
  }

  /// The drive has ended.
  void ask(bool on) {
    if (asking == on) return;
    asking = on;
    _changed();
  }

  void want(bool on) {
    if (wanted == on) return;
    wanted = on;
    _changed();
  }

  void _store() {
    _tidyPictures();
    _changed();
    // Writes wait for the load, so nothing stored before is overwritten.
    // One that fails does not stop the next.
    _saving = _saving
        .then((_) => loaded)
        .then((_) => _storage.setTripInputs([for (final e in _entries) e.encode()]))
        .catchError((Object _) {});
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
