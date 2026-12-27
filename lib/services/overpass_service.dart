import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../texts_errors.dart';
import 'api_config.dart';
import 'bounded_client.dart';
import 'speed_way.dart';
import 'way_cells.dart';
import 'way_store.dart';

class OverpassException implements Exception {
  final String message;

  /// True if a server answered 429 (too many requests).
  final bool rateLimited;

  /// The roads that were there all the same (some cells could not be loaded).
  final List<SpeedWay> found;

  /// True if the request probably was too big or too slow (not: the server
  /// is down or refuses), so asking for less may work.
  final bool splittable;
  OverpassException(
    this.message, {
    this.rateLimited = false,
    this.found = const [],
    this.splittable = false,
  });
  @override
  String toString() => message;
}

/// Fetches roads with their speed limits along a line from Overpass.
///
/// Roads are loaded per map cell and kept in a [WayStore] (on the phone), so
/// a drive over known ground needs no network and no waiting. Only missing
/// cells, or cells older than [storeTtl], are asked for. Requests are spaced
/// by [minGap] and a failing server is left alone for a while. Call it from
/// one place at a time.
class OverpassService {
  /// Saved roads older than this are loaded again (the old ones stay if that fails).
  static const storeTtl = Duration(days: 30);

  /// Cells per request: small answers do not run into the server's time limit.
  static const cellsPerRequest = 12;
  static const _downFor = Duration(minutes: 1);
  static const _skippedRoads =
      'footway|path|steps|cycleway|pedestrian|bridleway|corridor|platform|proposed|construction|raceway|bus_guideway|elevator';

  final http.Client _client;
  final List<String> endpoints;
  final Duration minGap;
  final Duration timeout;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;

  final WayStore _store;
  final Map<String, DateTime> _downUntil = {};
  DateTime? _lastRequest;

  OverpassService({
    http.Client? client,
    List<String>? endpoints,
    this.minGap = const Duration(seconds: 2),
    this.timeout = const Duration(seconds: 30),
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
    WayStore? store,
  }) : _store = store ?? WayStore(),
       _client = BoundedClient(client ?? http.Client()),
       endpoints = endpoints ?? ApiConfig.overpassEndpoints,
       _now = now ?? DateTime.now,
       _wait = wait ?? Future.delayed;

  /// The service of the app: saves the roads on the phone.
  factory OverpassService.onDisk() => OverpassService(store: WayStore.onDisk());

  /// Roads close to [line]. Throws [OverpassException] (with the roads that
  /// were found) if part of the line has no saved roads and no server gives
  /// them.
  Future<List<SpeedWay>> waysAlong(List<LatLng> line, {bool Function()? cancelled}) async {
    final cells = WayCells.along(line).toList()..sort();
    final ways = await _ensure(cells, cancelled, (all) => WayCells.near(all, line));
    return ways;
  }

  /// All roads within about [radius] metres of [centre]; the same rules as
  /// [waysAlong]: saved cells first, only missing or old ones are asked for.
  Future<List<SpeedWay>> waysAround(LatLng centre, {double radius = 2000, bool Function()? cancelled}) async {
    final cells = WayCells.around(centre, radius).toList()..sort();
    return _ensure(cells, cancelled, (all) => all.toList());
  }

  WayStore? _reader;
  Set<String> _held = const {};

  /// The roads around [centre] that a server once sent, without those of the
  /// road files. Never asks a server. Reads with a store of its own, so it does
  /// not get in the way of the loading.
  Future<List<RawWay>> savedAround(LatLng centre, {required double radius}) async {
    final reader = _store.dir == null ? _store : _reader ??= WayStore(dir: _store.dir);
    final cells = WayCells.around(centre, radius);
    reader.release(_held.difference(cells));
    _held = cells;
    reader.recheck();
    await reader.load(cells);
    return reader.rawIn(cells);
  }

  Future<List<SpeedWay>> _ensure(List<String> cells, bool Function()? cancelled,
      List<SpeedWay> Function(Iterable<SpeedWay>) pick) async {
    await _store.load(cells);
    bool fresh(String c) {
      final at = _store.fetchedAt(c);
      return at != null && _now().difference(at) < storeTtl;
    }

    final old = [for (final c in cells) if (!fresh(c)) c];
    OverpassException? error;
    // Nothing but refreshing to do and every server is down: keep the old ones.
    final refreshOnly = old.every((c) => _store.fetchedAt(c) != null);
    if (old.isNotEmpty && !(refreshOnly && endpoints.every(_isDown))) {
      for (var i = 0; i < old.length && error == null; i += cellsPerRequest) {
        if (cancelled?.call() ?? false) return const [];
        error = await _fetchCells(old.sublist(i, math.min(i + cellsPerRequest, old.length)));
      }
    }
    await _store.load(cells);
    final ways = pick(_store.waysIn(cells));
    _store.release(cells);
    if (cells.any((c) => _store.fetchedAt(c) == null)) {
      throw OverpassException(
        error?.message ?? ErrorTexts.noRoadData,
        rateLimited: error?.rateLimited ?? false,
        found: ways,
      );
    }
    return ways;
  }

  /// Loads and saves [group]. If the request was too big or too slow it is
  /// tried once more in two halves; not if the server is down or says 429.
  /// Returns the error that stopped it, else null.
  Future<OverpassException?> _fetchCells(List<String> group, {bool canSplit = true}) async {
    try {
      List<RawWay>? raw;
      await post(buildCellQuery(group), check: (body) async => raw = await _parseOff(body));
      await _store.put(group, raw!, _now());
      return null;
    } on OverpassException catch (e) {
      if (!canSplit || !e.splittable || e.rateLimited || group.length < 2) return e;
      final half = group.length ~/ 2;
      return await _fetchCells(group.sublist(0, half), canSplit: false) ??
          await _fetchCells(group.sublist(half), canSplit: false);
    }
  }

  /// Big answers are read in another isolate, so the screen does not stutter.
  static Future<List<RawWay>> _parseOff(String body) =>
      body.length > 100000 ? Isolate.run(() => parseRaw(body)) : Future.value(parseRaw(body));

  /// Sends [query] to the servers in turn and returns the first usable answer
  /// body; [check] throws [OverpassException] for an answer that is unusable.
  /// Throws [OverpassException] if no server gives one.
  Future<String> post(String query, {required FutureOr<void> Function(String body) check}) async {
    var rateLimited = false;
    var splittable = true; // until a failure shows it is not about the size
    var lastError = ErrorTexts.overpassSilent;
    final live = endpoints.where((e) => !_isDown(e)).toList();
    for (final endpoint in live.isEmpty ? endpoints : live) {
      await _pace();
      try {
        final res = await _client
            .post(
              Uri.parse(endpoint),
              headers: {'User-Agent': ApiConfig.userAgent},
              body: {'data': query},
            )
            .timeout(timeout);
        if (res.statusCode == 429) {
          rateLimited = true;
          lastError = ErrorTexts.overpassBusy;
        } else if (res.statusCode != 200) {
          lastError = ErrorTexts.overpassStatus(res.statusCode);
          if (res.statusCode != 504) splittable = false;
        } else {
          final body = utf8.decode(res.bodyBytes);
          await check(body);
          return body;
        }
      } on OverpassException catch (e) {
        lastError = e.message; // a 200 with a runtime error or an unreadable page
      } on TimeoutException {
        lastError = ErrorTexts.overpassSilent;
      } on ResponseTooLarge {
        lastError = ErrorTexts.overpassSilent; // a smaller request may do
      } catch (_) { // the caller gets it through lastError
        lastError = ErrorTexts.noOverpass;
        splittable = false;
      }
      _downUntil[endpoint] = _now().add(_downFor);
    }
    throw OverpassException(lastError, rateLimited: rateLimited, splittable: splittable && !rateLimited);
  }

  bool _isDown(String endpoint) {
    final until = _downUntil[endpoint];
    return until != null && _now().isBefore(until);
  }

  Future<void> _pace() async {
    final last = _lastRequest;
    if (last != null) {
      final wait = minGap - _now().difference(last);
      if (wait > Duration.zero) await _wait(wait);
    }
    _lastRequest = _now();
  }

  /// The Overpass query for map cells (public for tests).
  static String buildCellQuery(List<String> cells) {
    final parts = [
      for (final c in cells)
        () {
          final (s, w, n, e) = WayCells.bounds(c);
          return 'way(${s.toStringAsFixed(5)},${w.toStringAsFixed(5)},'
              '${n.toStringAsFixed(5)},${e.toStringAsFixed(5)})'
              '[highway][highway!~"^($_skippedRoads)\$"];';
        }(),
    ];
    return '[out:json][timeout:25];(${parts.join()});out tags geom qt;';
  }

  /// Reads an Overpass JSON answer into ways (public for tests). Broken
  /// elements are skipped; a broken or failed answer throws.
  static List<SpeedWay> parse(String body) => [for (final r in parseRaw(body)) r.toWay()];

  /// Like [parse], but as the raw roads that are saved.
  static List<RawWay> parseRaw(String body) {
    final Object? json;
    try {
      json = jsonDecode(body);
    } catch (_) {
      throw OverpassException(ErrorTexts.overpassUnreadable);
    }
    if (json is! Map<String, dynamic> || json['elements'] is! List) {
      throw OverpassException(ErrorTexts.overpassUnreadable);
    }
    // A server that ran out of time still answers 200 with a remark.
    final remark = json['remark'];
    if (remark is String && remark.contains('runtime error')) {
      throw OverpassException(ErrorTexts.overpassUnfinished);
    }
    final ways = <RawWay>[];
    for (final e in json['elements'] as List) {
      final way = _wayFrom(e);
      if (way != null) ways.add(way);
    }
    return ways;
  }

  static RawWay? _wayFrom(Object? e) {
    if (e is! Map<String, dynamic> || e['type'] != 'way') return null;
    final id = e['id'];
    final geometry = e['geometry'];
    if (id is! int || geometry is! List || geometry.length < 2) return null;
    try {
      final points = [
        for (final g in geometry)
          LatLng((g['lat'] as num).toDouble(), (g['lon'] as num).toDouble()),
      ];
      final tags = <String, String>{
        for (final t in ((e['tags'] as Map?) ?? const {}).entries)
          if (RawWay.keptTags.contains(t.key)) '${t.key}': '${t.value}',
      };
      return RawWay(id, points, tags);
    } catch (_) { // one odd element does not spoil the rest
      return null;
    }
  }
}
