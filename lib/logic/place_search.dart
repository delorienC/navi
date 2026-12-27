import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/geocoding_service.dart';
import '../texts.dart';
import '../texts_offline.dart';
import '../texts_screen.dart';
import 'saved_places.dart';
import '../services/storage_service.dart';
import '../services/own_map/land_pack.dart' show PlaceKind;
import '../services/phone_search/phone_search.dart';
import '../services/town_middle.dart';

/// The search field: what was typed, the hits, and the saved places.
class PlaceSearch extends ChangeNotifier {
  final GeocodingService _geocoder;
  final StorageService _storage;

  /// Where to look first; the position, else the map centre.
  final LatLng? Function() _near;

  final Future<List<Place>> Function(List<Place>) _mendTowns;

  /// Towns and streets on the phone, and what makes them quick to search.
  final Future<PhoneHits> Function(String query, LatLng? near) _onPhone;
  final Future<void> Function() _prepare;

  PlaceSearch(
    this._geocoder,
    this._storage,
    this._near, {
    Future<List<Place>> Function(List<Place>) mend = mendTowns,
    this._onPhone = searchOnPhone,
    this._prepare = prepareSearch,
  }) : _mendTowns = mend;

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
    try {
      await _prepare();
    } catch (_) {
      // Done at the first search then.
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

  /// No network: the hits are from the phone.
  bool offline = false;

  /// Offline: a house number was typed, which the phone does not know.
  bool noHouses = false;

  /// Offline: nothing was found because no state is on the phone.
  bool noState = false;

  /// So long the network may take while typing and after Enter; then the
  /// phone searches.
  static const patience = Duration(seconds: 4), _afterEnter = Duration(seconds: 12);
  static const _most = 10;

  /// Without network: the saved places, then towns and streets on the phone.
  Future<void> _offlineFallback(String text, int seq) async {
    if (!offline) return;
    final saved = SavedPlaces.search(text, home: home, work: work, recent: recent);
    PhoneHits found;
    try {
      found = await _onPhone(text, _near());
    } catch (_) {
      // the phone is the last resort: no hits then
      found = (hits: const [], house: false, noData: false);
    }
    if (_disposed || seq != _seq) return;
    results = [...saved, ...found.hits.map(_place).where((p) => !saved.contains(p))].take(_most).toList();
    noHouses = found.house;
    noState = results.isEmpty && found.noData;
    error = results.isNotEmpty
        ? OfflineTexts.searchOfflineNote
        : (noState ? OfflineTexts.searchNoState : OfflineTexts.searchOfflineEmpty);
  }

  static Place _place(PhoneHit h) {
    final kind = switch (h.kind) {
      PlaceKind.city || PlaceKind.town => OfflineTexts.city,
      PlaceKind.village || PlaceKind.hamlet => OfflineTexts.village,
      PlaceKind.suburb => OfflineTexts.suburb,
      null => null,
    };
    final town = h.town, beside = h.beside, where = h.part == null ? town : '${h.part}, $town';
    final subtitle = kind == null
        ? (where == null ? '' : OfflineTexts.streetIn(beside == null ? where : OfflineTexts.near(where, beside)))
        : (town == null ? kind : OfflineTexts.near(kind, town));
    return Place(
      name: h.name,
      subtitle: subtitle,
      location: h.at,
      sign: kind == null ? PlaceSign.street : PlaceSign.town,
    );
  }

  Future<void> run(String text, {bool submitted = false}) async {
    final seq = ++_seq;
    offline = noHouses = noState = false;
    try {
      final res = await _geocoder
          .search(text, near: _near(), submitted: submitted)
          .timeout(submitted ? _afterEnter : patience);
      if (_disposed || seq != _seq) return;
      results = res;
      error = res.isEmpty ? ScreenTexts.nothingFound : null;
    } on SuggestionsUnavailableException catch (e) {
      if (_disposed || seq != _seq) return;
      error = e.offline ? Texts.searchErrorOffline : Texts.searchErrorSuggestions;
      offline = e.offline;
    } catch (e) {
      if (_disposed || seq != _seq) return;
      offline = GeocodingService.isConnectionError(e);
      error = offline ? Texts.searchErrorOffline : Texts.searchErrorFailed;
    }
    await _offlineFallback(text, seq);
    if (_disposed || seq != _seq) return;
    searching = false;
    _changed();
  }

  /// Enter in the field: the first hit if there is one, else a real search.
  /// Several of one name from the phone: the driver has to choose.
  Place? submit(String text) {
    _debounce?.cancel();
    if (offline && results.where((p) => p.name == results.first.name).length > 1) return null;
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
    } catch (_) {} // the shown list is emptied all the same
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
