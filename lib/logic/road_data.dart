import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/api_config.dart';
import '../services/road_data/phone_network.dart';
import '../services/phone_search/town_list.dart';
import '../services/road_data/road_library.dart';
import '../services/road_data/state_download.dart';
import '../services/road_data/state_info.dart';
import '../services/road_pack.dart';

part 'road_data_queue.dart';

/// What happened last, to tell the driver once.
enum RoadNews { done, interrupted, corrupt, failed, updated, declined }

/// A state on the phone: its roads and, with [land], what the own map needs.
typedef LocalState = ({String date, int size, bool land});

/// The road data of the states: which are on the phone, which are loaded next,
/// and the two questions to the driver. Without a base address nothing is
/// loaded or asked; states already on the phone can still be deleted.
class RoadData extends ChangeNotifier with _Queue {
  static RoadData instance = RoadData();

  @override
  final String base;
  @override
  final http.Client client;
  @override
  final RoadLibrary library;
  @override
  final PhoneNetwork network;
  final Future<String> Function() _list;
  @override
  final DateTime Function() now;

  List<StateInfo> states = [];
  @override
  final present = <String, LocalState>{};

  /// The driver's answer to the question before the first load; null: not asked.
  bool? consent;

  /// States a route needs while the driver was not asked yet.
  List<String> question = [];

  /// States with a newer version that is only suggested (no Wi-Fi).
  List<String> offer = [];

  Future<void>? _ready;

  RoadData({
    String? base,
    http.Client? client,
    RoadLibrary? library,
    PhoneNetwork? network,
    Future<String> Function()? list,
    DateTime Function()? now,
  }) : base = base ?? ApiConfig.roadDataBase,
       client = client ?? http.Client(),
       library = library ?? RoadLibrary.instance,
       network = network ?? PhoneNetwork(),
       _list = list ?? (() => rootBundle.loadString('assets/roads/states.json')),
       now = now ?? DateTime.now;

  /// States can be loaded.
  bool get enabled => base.isNotEmpty;

  /// There is something to do on the page: load, or delete what is there.
  bool get useful => enabled || present.isNotEmpty;

  StateInfo? state(String id) => states.where((s) => s.id == id).firstOrNull;
  String nameOf(String id) => state(id)?.name ?? id;

  /// Once: the list of states, what is on the phone, unfinished loads and new
  /// versions.
  Future<void> init() => _ready ??= _init();

  Future<void> _init() async {
    try {
      states = StateInfo.parse(await _list());
    } catch (_) {} // without the list no state is offered
    await scan();
    if (!enabled) return _changed();
    final prefs = await SharedPreferences.getInstance();
    consent = prefs.getBool('roadData.consent');
    _changed();
    if (consent != true) return;
    await want(prefs.getStringList('roadData.wanted') ?? const []);
    unawaited(checkUpdates());
  }

  /// Looks which states are there. A file that came with the app is used, but
  /// is no state: it may hold only a part of one.
  @override
  Future<void> scan() async {
    final found = <String, LocalState>{};
    final lands = await library.landFiles();
    Future<void> add(String id, String path) async {
      final pack = RoadPack.open(path);
      if (pack == null) return;
      pack.close();
      if (!pack.sound) return;
      final date = pack.date;
      final land = await lands[id]?.length();
      found[id] = (date: date, size: await File(path).length() + (land ?? 0), land: land != null);
    }

    for (final f in (await library.loaded()).entries) {
      await add(f.key, f.value.path);
    }
    present
      ..clear()
      ..addAll(found);
  }

  /// A route (or, without one, the place of the car): loads the states missing
  /// on it, the first one first, or asks before the very first load.
  Future<void> route(List<LatLng> line) async {
    if (!enabled) return;
    await init();
    final need = statesAlong(states, line, {
      for (final id in present.keys)
        if (complete(id)) id,
    });
    if (need.isEmpty || consent == false) return;
    if (consent == null) {
      if (listEquals(question, need)) return;
      question = need;
      _changed();
      return;
    }
    await want(need, first: true);
  }

  /// The driver's answer to [question].
  Future<void> answer(bool yes) async {
    final asked = question;
    question = [];
    consent = yes;
    await (await SharedPreferences.getInstance()).setBool('roadData.consent', yes);
    if (yes) {
      await want(asked, first: true);
    } else {
      tell(RoadNews.declined, null);
    }
  }

  /// Newer versions: loaded at once when it costs nothing, else suggested, at
  /// most once a week after "later".
  Future<void> checkUpdates() async {
    if (consent != true) return;
    final Map<String, RemoteState> there;
    try {
      there = await index();
    } catch (_) {
      // no network: looked for again another time
      return;
    }
    final newer = [
      for (final p in present.entries)
        if (there[p.key] case final remote? when _isNewer(remote.date, p.value)) p.key,
    ];
    if (newer.isEmpty) return;
    if (await network.unmetered()) {
      await want(newer, update: true);
      return;
    }
    final later = (await SharedPreferences.getInstance()).getInt('roadData.later');
    if (later != null && now().difference(DateTime.fromMillisecondsSinceEpoch(later)) < const Duration(days: 7)) return;
    offer = newer;
    _changed();
  }

  static bool _isNewer(String date, LocalState have) {
    final a = DateTime.tryParse(date), b = DateTime.tryParse(have.date);
    if (a == null || b == null) return false;
    return a.isAfter(b);
  }

  Future<void> acceptOffer() async {
    final wanted = offer;
    offer = [];
    await want(wanted, update: true);
  }

  Future<void> later() async {
    offer = [];
    _changed();
    await (await SharedPreferences.getInstance()).setInt('roadData.later', now().millisecondsSinceEpoch);
  }

  /// Both files of a state are on the phone. Those loaded before the app drew
  /// maps itself have only the roads.
  bool complete(String id) => switch (present[id]) {
    null => false,
    final have => have.land || (state(id)?.land ?? 0) == 0,
  };

  /// How much of a state is still to be loaded, in bytes.
  int missingOf(StateInfo s) => complete(s.id) ? 0 : (present.containsKey(s.id) ? s.land : s.size);

  /// The states not wholly on the phone yet, and what is missing together.
  List<String> get missing => [
    for (final s in states)
      if (!complete(s.id)) s.id,
  ];
  int get missingSize => states.fold(0, (a, s) => a + missingOf(s));

  /// Every state that is missing is on its way.
  bool get wholeWanted => missing.isNotEmpty && missing.every(queue.contains);

  /// How much of the whole country is on the phone, 0 to 1.
  double get wholeProgress {
    final all = states.fold<int>(0, (a, s) => a + s.size);
    final s = loading == null ? null : state(loading!);
    final now = s == null ? 0.0 : missingOf(s) * progress;
    return all == 0 ? 0 : (1 - (missingSize - now) / all).clamp(0, 1);
  }

  /// Removes all states, also what arrived of an unfinished one.
  Future<void> deleteAll() async {
    await cancel();
    await for (final f in (await library.folder).list()) {
      if (f is File) await f.delete();
    }
    await library.refresh();
    await scan();
    _changed();
  }

  /// Removes a loaded state.
  Future<void> delete(String id) async {
    await (await library.loaded())[id]?.delete();
    final land = (await library.landFiles())[id];
    await land?.delete();
    final towns = File('${land?.path}${TownList.ending}');
    if (await towns.exists()) await towns.delete();
    await library.refresh();
    await scan();
    _changed();
  }
}
