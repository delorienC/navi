import 'package:latlong2/latlong.dart';

import '../logic/battery_use.dart';
import '../logic/voice_level.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../logic/map_view.dart';
import '../logic/note_settings.dart';
import '../logic/time_window.dart';
import '../models.dart';
import 'own_trail.dart';
import 'town_gate.dart';

/// The limit in force with its length, the stretches and the town borders, as saved.
typedef SavedMarks = ({List<String> limit, List<String> length, List<String> trails, List<String> gates});

/// What the app keeps on the phone: the last destinations, home and work, and
/// what the driver marked.
class StorageService {
  static const _recentKey = 'recent_places';
  static const _homeKey = 'fav_home';
  static const _workKey = 'fav_work';
  static const _modeKey = 'travel_mode';
  static const _voiceKey = 'voice_on';
  static const _voiceLevelKey = 'voice_level';
  static const _headUpHintKey = 'head_up_hint_seen';
  static const _permitKey = 'parking_permit';
  static const _ownLimitKey = 'own_limit';
  static const _limitLengthKey = 'own_limit_length';
  static const _ownTrailsKey = 'own_trails';
  static const _townGatesKey = 'town_gates';
  static const _mapViewKey = 'map_view';
  static const _roadReportsKey = 'road_reports';
  static const _noteSettingsKey = 'note_settings';
  static const _noteQueueKey = 'note_queue';
  static const _gameKey = 'sign_game';
  static const _absentKey = 'absent_points';
  static const _platesKey = 'plates_added';
  static const _batteryKey = 'battery_drives';
  static const _tripInputsKey = 'trip_inputs';
  static const maxOwnTrails = 500, maxTownGates = 500;

  Future<SharedPreferences> get _p => SharedPreferences.getInstance();

  /// Signs of OpenStreetMap that do not exist, as the driver said.
  Future<List<String>> absentPoints() async => (await _p).getStringList(_absentKey) ?? const [];
  Future<void> setAbsentPoints(List<String> v) async => (await _p).setStringList(_absentKey, v);

  /// What the driver has added below signs, see PlateMemory.
  Future<List<String>> platesAdded() async => (await _p).getStringList(_platesKey) ?? const [];
  Future<void> setPlatesAdded(List<String> v) async => (await _p).setStringList(_platesKey, v);

  /// What the battery lost on the last drives, the newest first.
  Future<List<DriveUse>> batteryDrives() async => [
    for (final s in (await _p).getStringList(_batteryKey) ?? const <String>[])
      DriveUse.fromJson(jsonDecode(s) as Map<String, dynamic>),
  ];
  Future<void> setBatteryDrives(List<DriveUse> drives) async =>
      (await _p).setStringList(_batteryKey, [for (final d in drives) jsonEncode(d.toJson())]);

  Future<List<Place>> recent() async {
    final raw = (await _p).getStringList(_recentKey) ?? const [];
    return raw.map((s) => Place.fromJson(jsonDecode(s) as Map<String, dynamic>)).toList();
  }

  Future<void> addRecent(Place place) async {
    final list = await recent();
    list.remove(place);
    list.insert(0, place);
    await setRecent(list.take(15).toList());
  }

  Future<void> setRecent(List<Place> places) async =>
      (await _p).setStringList(_recentKey, [for (final p in places) jsonEncode(p.toJson())]);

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

  Future<MapViewSettings> mapView() async => MapViewSettings.decode((await _p).getString(_mapViewKey));
  Future<void> setMapView(MapViewSettings v) async => (await _p).setString(_mapViewKey, v.encode());

  /// The saved sound level; an old on/off choice becomes on/off.
  Future<VoiceLevel> voiceLevel() async {
    final p = await _p;
    return VoiceLevel.parse(p.getString(_voiceLevelKey)) ?? VoiceLevel.fromLegacy(p.getBool(_voiceKey) ?? true);
  }

  Future<void> setVoiceLevel(VoiceLevel v) async => (await _p).setString(_voiceLevelKey, v.name);

  Future<bool> voiceOn() async => (await _p).getBool(_voiceKey) ?? true;
  Future<void> setVoiceOn(bool v) async => (await _p).setBool(_voiceKey, v);

  /// The zone of the driver's parking permit and the town it is for.
  Future<(String, LatLng?)> permit() async {
    final v = (await _p).getStringList(_permitKey) ?? const [];
    final lat = v.length == 3 ? double.tryParse(v[1]) : null, lon = v.length == 3 ? double.tryParse(v[2]) : null;
    return (v.firstOrNull ?? '', lat == null || lon == null ? null : LatLng(lat, lon));
  }

  Future<void> setPermit(String zone, LatLng? town) async => zone.isEmpty
      ? (await _p).remove(_permitKey)
      : (await _p).setStringList(_permitKey, [
          zone,
          if (town != null) ...['${town.latitude}', '${town.longitude}'],
        ]);

  Future<bool> headUpHintSeen() async => (await _p).getBool(_headUpHintKey) ?? false;
  Future<void> setHeadUpHintSeen() async => (await _p).setBool(_headUpHintKey, true);

  /// The speed limit the driver set during the navigation: the tapped sign,
  /// the limit it stands for (-1 is no limit) and when it was saved.
  Future<({int sign, int kmh, DateTime savedAt, TimeWindow? window})?> ownLimit() async {
    final raw = (await _p).getStringList(_ownLimitKey);
    if (raw == null || (raw.length != 3 && raw.length != 5)) return null;
    final sign = int.tryParse(raw[0]), kmh = int.tryParse(raw[1]), ms = int.tryParse(raw[2]);
    if (sign == null || kmh == null || ms == null) return null;
    final from = raw.length == 5 ? int.tryParse(raw[3]) : null, to = raw.length == 5 ? int.tryParse(raw[4]) : null;
    final window = from != null && to != null ? TimeWindow.fromJson([from, to]) : null;
    return (sign: sign, kmh: kmh, savedAt: DateTime.fromMillisecondsSinceEpoch(ms), window: window);
  }

  Future<void> setOwnLimit(int sign, int kmh, DateTime at, {TimeWindow? window}) async =>
      (await _p).setStringList(_ownLimitKey, [
        '$sign',
        '$kmh',
        '${at.millisecondsSinceEpoch}',
        if (window != null) ...['${window.from}', '${window.to}'],
      ]);

  Future<void> clearOwnLimit() async {
    await (await _p).remove(_ownLimitKey);
    await clearLimitLength();
  }

  /// The length of the own limit and how much of it has been driven, at [at].
  Future<({int sign, int length, double driven, LatLng at})?> limitLength() async {
    final raw = (await _p).getStringList(_limitLengthKey);
    if (raw == null || raw.length != 5) return null;
    final sign = int.tryParse(raw[0]), length = int.tryParse(raw[1]), driven = double.tryParse(raw[2]);
    final lat = double.tryParse(raw[3]), lon = double.tryParse(raw[4]);
    if (sign == null || length == null || driven == null || lat == null || lon == null) return null;
    return (sign: sign, length: length, driven: driven, at: LatLng(lat, lon));
  }

  Future<void> setLimitLength(int sign, int length, double driven, LatLng at) async =>
      (await _p).setStringList(_limitLengthKey, ['$sign', '$length', '$driven', '${at.latitude}', '${at.longitude}']);

  Future<void> clearLimitLength() async => (await _p).remove(_limitLengthKey);

  /// The stretches with an own limit, oldest first. On a later drive along
  /// the same stretch the limit is set again.
  Future<List<OwnTrail>> ownTrails() async {
    final raw = (await _p).getStringList(_ownTrailsKey) ?? const [];
    return [
      for (final r in raw)
        if (OwnTrail.decode(r) case final t? when !t.isTownLeftover) t,
    ];
  }

  /// Adds a stretch, replacing the same stretch saved before, and keeps only
  /// the last [maxOwnTrails].
  Future<void> addOwnTrail(OwnTrail trail) => _changeTrails(() async {
    final kept = [
      for (final t in await ownTrails())
        if (!sameStretch(t, trail)) t.encode(),
    ];
    final raw = [...kept, trail.encode()];
    await (await _p).setStringList(
      _ownTrailsKey,
      raw.length > maxOwnTrails ? raw.sublist(raw.length - maxOwnTrails) : raw,
    );
  });

  /// Changes of the stretches one after the other, so none is lost. A failed
  /// one is reported to its caller and does not hold up the next.
  Future<void> _trails = Future.value();

  Future<void> _changeTrails(Future<void> Function() change) {
    final done = _trails.then((_) => change());
    _trails = done.then((_) {}, onError: (_) {});
    return done;
  }

  /// Changes all that is kept of limits and town borders at once, as it is saved: also
  /// entries this version cannot read.
  Future<void> changeMarks(SavedMarks Function(SavedMarks now) change) => _changeTrails(() {
    final done = _gateChanges.then((_) async {
      final p = await _p;
      final keys = [_ownLimitKey, _limitLengthKey, _ownTrailsKey, _townGatesKey];
      final [limit, length, trails, gates] = [for (final k in keys) p.getStringList(k) ?? const <String>[]];
      final now = (limit: limit, length: length, trails: trails, gates: gates), to = change(now);
      if (to == now) return; // only looked at
      for (final (i, list) in [to.limit, to.length, to.trails, to.gates].indexed) {
        list.isEmpty ? await p.remove(keys[i]) : await p.setStringList(keys[i], list);
      }
    });
    _gateChanges = done.catchError((Object _) {});
    return done;
  });

  /// Forgets exactly this stretch and no other that lies about the same place.
  Future<void> dropOwnTrail(OwnTrail trail) => _changeTrails(() async {
    final kept = [
      for (final t in await ownTrails())
        if (t.encode() != trail.encode()) t.encode(),
    ];
    await (await _p).setStringList(_ownTrailsKey, kept);
  });

  /// Forgets a stretch, e.g. when the driver switched its limit off.
  Future<void> removeOwnTrail(OwnTrail trail) => _changeTrails(() async {
    final kept = [
      for (final t in await ownTrails())
        if (!sameStretch(t, trail)) t.encode(),
    ];
    await (await _p).setStringList(_ownTrailsKey, kept);
  });

  /// The town borders the driver marked; on the way back the town begins and
  /// ends there by itself. Oldest first.
  Future<List<TownGate>> townGates() async {
    await _gateChanges;
    final raw = (await _p).getStringList(_townGatesKey) ?? const [];
    return [for (final r in raw) ?TownGate.decode(r)];
  }

  Future<void> setTownGates(List<TownGate> gates) async =>
      (await _p).setStringList(_townGatesKey, [for (final g in gates) g.encode()]);

  /// Takes [removed] out of the saved borders and adds [added]. All others
  /// stay, also those the caller has not read yet or that cannot be read.
  Future<void> changeTownGates({
    required List<TownGate> removed,
    required List<TownGate> added,
  }) => _gateChanges = _gateChanges
      .then((_) async {
        final gone = {for (final g in removed) g.encode()};
        final kept = [
          for (final r in (await _p).getStringList(_townGatesKey) ?? const <String>[])
            if (TownGate.decode(r) case final g?) ...[if (!gone.contains(g.encode()) && !added.any(g.sameAs)) r] else r,
        ];
        final all = [...kept, for (final g in added) g.encode()];
        await (await _p).setStringList(
          _townGatesKey,
          all.length > maxTownGates ? all.sublist(all.length - maxTownGates) : all,
        );
      })
      .catchError((Object _) {});

  /// One change after the other; one that fails does not stop the next.
  Future<void> _gateChanges = Future.value();

  /// The reports of the driver (roadworks, closure, jam) as they were saved.
  Future<List<String>> roadReportsRaw() async => (await _p).getStringList(_roadReportsKey) ?? const [];

  Future<void> setRoadReports(List<String> encoded) async => (await _p).setStringList(_roadReportsKey, encoded);

  /// Whether the notes of a drive go to OpenStreetMap, and whether to ask.
  Future<NoteSettings> noteSettings() async => NoteSettings.decode((await _p).getString(_noteSettingsKey));
  Future<void> setNoteSettings(NoteSettings s) async => (await _p).setString(_noteSettingsKey, s.encode());

  /// The notes that could not be sent yet, as saved by the queue.
  Future<List<String>> noteQueue() async => (await _p).getStringList(_noteQueueKey) ?? const [];
  Future<void> setNoteQueue(List<String> encoded) async => (await _p).setStringList(_noteQueueKey, encoded);

  /// The inputs of a drive that are not checked yet.
  Future<List<String>> tripInputs() async => (await _p).getStringList(_tripInputsKey) ?? const [];
  Future<void> setTripInputs(List<String> encoded) async => (await _p).setStringList(_tripInputsKey, encoded);

  /// The game mode: on or off, the signs, the counted inputs and the points of [day].
  /// Before version 2 "Schild Ampel" was the only way to note the lights, so
  /// those entries are the lights themselves and not the warning sign.
  Future<({bool on, List<String> signs, List<String> counted, String day, int points})> game() async {
    final m = jsonDecode((await _p).getString(_gameKey) ?? '{}') as Map<String, dynamic>;
    List<String> list(String key) => [...(m[key] as List? ?? const []).cast<String>()];
    final signs = list('signs');
    return (
      on: m['on'] == true,
      signs: m['version'] == null ? [for (final s in signs) _oldLight(s)] : signs,
      counted: list('counted'),
      day: m['day'] as String? ?? '',
      points: m['points'] as int? ?? 0,
    );
  }

  static const _gameVersion = 2;

  static String _oldLight(String sign) => sign.replaceFirst('"kind":"trafficLight"', '"kind":"trafficLightHere"');

  Future<void> setGame({
    required bool on,
    required List<String> signs,
    required List<String> counted,
    required String day,
    required int points,
  }) async => (await _p).setString(
    _gameKey,
    jsonEncode({'version': _gameVersion, 'on': on, 'signs': signs, 'counted': counted, 'day': day, 'points': points}),
  );
}
