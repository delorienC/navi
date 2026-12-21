import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';

/// Speichert zuletzt gesuchte Ziele und Favoriten (Zuhause, Arbeit) auf dem Gerät.
class StorageService {
  static const _recentKey = 'recent_places';
  static const _homeKey = 'fav_home';
  static const _workKey = 'fav_work';
  static const _modeKey = 'travel_mode';
  static const _voiceKey = 'voice_on';
  static const _headUpHintKey = 'head_up_hint_seen';

  Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  Future<List<Place>> recent() async {
    final raw = (await _p).getStringList(_recentKey) ?? const [];
    return raw.map((s) => Place.fromJson(jsonDecode(s) as Map<String, dynamic>)).toList();
  }

  Future<void> addRecent(Place place) async {
    final list = await recent();
    list.remove(place);
    list.insert(0, place);
    await (await _p).setStringList(
        _recentKey, list.take(15).map((p) => jsonEncode(p.toJson())).toList());
  }

  Future<void> clearRecent() async => (await _p).remove(_recentKey);

  Future<Place?> _getPlace(String key) async {
    final s = (await _p).getString(key);
    return s == null ? null : Place.fromJson(jsonDecode(s) as Map<String, dynamic>);
  }

  Future<Place?> home() => _getPlace(_homeKey);
  Future<Place?> work() => _getPlace(_workKey);
  Future<void> setHome(Place p) async => (await _p).setString(_homeKey, jsonEncode(p.toJson()));
  Future<void> setWork(Place p) async => (await _p).setString(_workKey, jsonEncode(p.toJson()));

  Future<TravelMode> travelMode() async {
    final i = (await _p).getInt(_modeKey) ?? 0;
    return TravelMode.values[i.clamp(0, TravelMode.values.length - 1)];
  }

  Future<void> setTravelMode(TravelMode m) async => (await _p).setInt(_modeKey, m.index);

  Future<bool> voiceOn() async => (await _p).getBool(_voiceKey) ?? true;
  Future<void> setVoiceOn(bool v) async => (await _p).setBool(_voiceKey, v);

  Future<bool> headUpHintSeen() async => (await _p).getBool(_headUpHintKey) ?? false;
  Future<void> setHeadUpHintSeen() async => (await _p).setBool(_headUpHintKey, true);
}
