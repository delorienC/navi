import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geocoding_service.dart';
import '../texts.dart';
import '../texts_offline.dart';
import 'saved_places.dart';
import '../services/storage_service.dart';
import '../services/town_middle.dart';

/// The search field: what was typed, the hits, and the saved places.
class PlaceSearch extends ChangeNotifier {
  final GeocodingService _geocoder;
  final StorageService _storage;

  /// Where to look first; the position, else the map centre.
  final LatLng? Function() _near;

  final Future<List<Place>> Function(List<Place>) _mendTowns;

  PlaceSearch(this._geocoder, this._storage, this._near, {Future<List<Place>> Function(List<Place>) mend = mendTowns})
      : _mendTowns = mend;

  Timer? _debounce;
  int _seq = 0;
  bool _disposed = false;

  String query = '';
  List<Place> results = [];
  List<Place> recent = [];
  Place? home;
  Place? work;
  bool searching = false;
  String? error;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> loadSaved() async {
    final recent = await _read(_storage.recent, <Place>[]);
    final home = await _read(_storage.home, null);
    final work = await _read(_storage.work, null);
    if (_disposed) return;
    this.recent = recent;
    this.home = home;
    this.work = work;
    _changed();
    if (!_mended) await _mend();
  }

  bool _mended = false;

  /// Puts towns right that were saved with their middle in the woods.
  Future<void> _mend() async {
    _mended = true;
    try {
      final before = recent, after = await _mendTowns(before);
      if (_disposed || !identical(recent, before) || listEquals(before, after)) return;
      await _storage.setRecent(after);
      recent = after;
      _changed();
    } catch (_) {
      // They stay as they are.
    }
  }

  /// A broken entry in the store must not stop the app.
  Future<T> _read<T>(Future<T> Function() read, T fallback) async {
    try {
      return await read();
    } catch (_) {
      return fallback;
    }
  }

  void onChanged(String text) {
    query = text;
    _debounce?.cancel();
    if (text.trim().length < 2) {
      _seq++;
      results = [];
      searching = false;
      error = null;
      _changed();
      return;
    }
    searching = true;
    _changed();
    _debounce = Timer(const Duration(milliseconds: 450), () => run(text));
  }

  /// No network: the hits are only the saved places.
  bool offline = false;

  /// Without network only the saved places are searched.
  void _offlineFallback(String text) {
    if (!offline) return;
    results = SavedPlaces.search(text, home: home, work: work, recent: recent);
    error = results.isEmpty ? OfflineTexts.searchOfflineEmpty : OfflineTexts.searchOfflineNote;
  }

  Future<void> run(String text, {bool submitted = false}) async {
    final seq = ++_seq;
    offline = false;
    try {
      final res = await _geocoder.search(text, near: _near(), submitted: submitted);
      if (_disposed || seq != _seq) return;
      results = res;
      error = res.isEmpty ? 'Nichts gefunden' : null;
    } on SuggestionsUnavailableException catch (e) {
      if (_disposed || seq != _seq) return;
      error = e.offline ? Texts.searchErrorOffline : Texts.searchErrorSuggestions;
      offline = e.offline;
    } catch (e) {
      if (_disposed || seq != _seq) return;
      offline = GeocodingService.isConnectionError(e);
      error = offline ? Texts.searchErrorOffline : Texts.searchErrorFailed;
    }
    _offlineFallback(text);
    searching = false;
    _changed();
  }

  /// Enter in the field: the first hit if there is one, else a real search.
  Place? submit(String text) {
    _debounce?.cancel();
    if (results.isNotEmpty) return results.first;
    run(text, submitted: true);
    return null;
  }

  /// Shows [text] in the field without searching.
  void show(String text) {
    _debounce?.cancel();
    _seq++;
    query = text;
    results = [];
    searching = false;
    error = null;
    _changed();
  }

  void clear() => show('');

  Future<void> remember(Place p) async {
    try {
      await _storage.addRecent(p);
      recent = await _storage.recent();
      _changed();
    } catch (_) {
      // The route must not wait for the history.
    }
  }

  Future<void> clearHistory() async {
    try {
      await _storage.clearRecent();
    } catch (_) {}
    recent = [];
    _changed();
  }

  Future<void> saveFavorite(Place place, {required bool home}) async {
    if (home) {
      await _storage.setHome(place);
    } else {
      await _storage.setWork(place);
    }
    await loadSaved();
  }
}
