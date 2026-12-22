import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'api_config.dart';
import 'speed_way.dart';
import 'way_cells.dart';
import 'way_store.dart';

class OverpassException implements Exception {
  final String message;

  /// True if a server answered 429 (too many requests).
  final bool rateLimited;

  /// The roads that were there all the same (some cells could not be loaded).
  final List<SpeedWay> found;
  OverpassException(this.message, {this.rateLimited = false, this.found = const []});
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
       _client = client ?? http.Client(),
       endpoints = endpoints ?? ApiConfig.overpassEndpoints,
       _now = now ?? DateTime.now,
       _wait = wait ?? Future.delayed;

  /// The service of the app: saves the roads on the phone.
  factory OverpassService.onDisk() => OverpassService(store: WayStore.onDisk());

  /// Roads close to [line]. Throws [OverpassException] (with the roads that
  /// were found) if part of the line has no saved roads and no server gives
  /// them.
  Future<List<SpeedWay>> waysAlong(List<LatLng> line, {bool Function()? cancelled}) async {
    await _store.ensureLoaded();
    final cells = WayCells.along(line).toList()..sort();
    bool fresh(String c) {
      final at = _store.fetchedAt(c);
      return at != null && _now().difference(at) < storeTtl;
    }

    final old = [for (final c in cells) if (!fresh(c)) c];
    OverpassException? error;
    // Nothing but refreshing to do and every server is down: keep the old ones.
    final refreshOnly = old.every((c) => _store.fetchedAt(c) != null);
    if (old.isNotEmpty && !(refreshOnly && endpoints.every(_isDown))) {
      for (var i = 0; i < old.length; i += cellsPerRequest) {
        if (cancelled?.call() ?? false) return const [];
        final group = old.sublist(i, math.min(i + cellsPerRequest, old.length));
        try {
          final raw = parseRaw(await post(buildCellQuery(group), check: parseRaw));
          _store.put(group, raw, _now());
          await _store.save();
        } on OverpassException catch (e) {
          error = e;
          break; // the next request would fail as well
        }
      }
    }
    final ways = WayCells.near(_store.waysIn(cells), line);
    if (cells.any((c) => _store.fetchedAt(c) == null)) {
      throw OverpassException(
        error?.message ?? 'Keine Straßendaten',
        rateLimited: error?.rateLimited ?? false,
        found: ways,
      );
    }
    return ways;
  }

  /// Sends [query] to the servers in turn and returns the first usable answer
  /// body; [check] throws [OverpassException] for an answer that is unusable.
  /// Throws [OverpassException] if no server gives one.
  Future<String> post(String query, {required void Function(String body) check}) async {
    var rateLimited = false;
    var lastError = 'Keine Antwort vom Overpass-Server';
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
          lastError = 'Overpass: zu viele Anfragen';
        } else if (res.statusCode != 200) {
          lastError = 'Overpass antwortet mit ${res.statusCode}';
        } else {
          final body = utf8.decode(res.bodyBytes);
          check(body);
          return body;
        }
      } on OverpassException catch (e) {
        lastError = e.message;
      } catch (_) {
        lastError = 'Keine Verbindung zum Overpass-Server';
      }
      _downUntil[endpoint] = _now().add(_downFor);
    }
    throw OverpassException(lastError, rateLimited: rateLimited);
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
      throw OverpassException('Overpass-Antwort nicht lesbar');
    }
    if (json is! Map<String, dynamic> || json['elements'] is! List) {
      throw OverpassException('Overpass-Antwort nicht lesbar');
    }
    // A server that ran out of time still answers 200 with a remark.
    final remark = json['remark'];
    if (remark is String && remark.contains('runtime error')) {
      throw OverpassException('Overpass-Abfrage nicht fertig geworden');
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
    } catch (_) {
      return null;
    }
  }
}
