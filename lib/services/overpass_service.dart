import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'api_config.dart';
import 'speed_way.dart';

class OverpassException implements Exception {
  final String message;

  /// True if a server answered 429 (too many requests).
  final bool rateLimited;
  OverpassException(this.message, {this.rateLimited = false});
  @override
  String toString() => message;
}

/// Fetches roads with their speed limits along a line from Overpass.
///
/// One request per piece of a route, never per GPS fix. Results are kept for
/// [cacheTtl]; requests are spaced by [minGap] and a failing server is left
/// alone for a while. Call it from one place at a time.
class OverpassService {
  static const cacheTtl = Duration(hours: 24);
  static const _downFor = Duration(minutes: 1);
  static const _skippedRoads =
      'footway|path|steps|cycleway|pedestrian|bridleway|corridor|platform|proposed|construction|raceway|bus_guideway|elevator';

  final http.Client _client;
  final List<String> endpoints;
  final Duration minGap;
  final Duration timeout;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;

  final Map<String, (DateTime, List<SpeedWay>)> _cache = {};
  final Map<String, DateTime> _downUntil = {};
  DateTime? _lastRequest;

  OverpassService({
    http.Client? client,
    List<String>? endpoints,
    this.minGap = const Duration(seconds: 2),
    this.timeout = const Duration(seconds: 30),
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
  }) : _client = client ?? http.Client(),
       endpoints = endpoints ?? ApiConfig.overpassEndpoints,
       _now = now ?? DateTime.now,
       _wait = wait ?? Future.delayed;

  /// Roads within 30 m of [line]. Throws [OverpassException] if no server
  /// gives a usable answer.
  Future<List<SpeedWay>> waysAlong(List<LatLng> line) async {
    final query = buildQuery(line);
    final hit = _cache[query];
    if (hit != null && _now().difference(hit.$1) < cacheTtl) return hit.$2;
    final ways = parse(await post(query, check: parse));
    _cache[query] = (_now(), ways);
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

  /// The Overpass query for a line (public for tests).
  static String buildQuery(List<LatLng> line) {
    final coords = line
        .map((p) => '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}')
        .join(',');
    return '[out:json][timeout:25];'
        'way(around:30,$coords)[highway][highway!~"^($_skippedRoads)\$"];'
        'out tags geom qt;';
  }

  /// Reads an Overpass JSON answer into ways (public for tests). Broken
  /// elements are skipped; a broken or failed answer throws.
  static List<SpeedWay> parse(String body) {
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
    final ways = <SpeedWay>[];
    for (final e in json['elements'] as List) {
      final way = _wayFrom(e);
      if (way != null) ways.add(way);
    }
    return ways;
  }

  static SpeedWay? _wayFrom(Object? e) {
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
        for (final t in ((e['tags'] as Map?) ?? const {}).entries) '${t.key}': '${t.value}',
      };
      return SpeedWay.fromTags(id, points, tags);
    } catch (_) {
      return null;
    }
  }
}
