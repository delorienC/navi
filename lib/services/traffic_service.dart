import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

import '../models.dart';
import '../traffic_models.dart';
import 'api_config.dart';
import 'bounded_client.dart';
import 'traffic_events.dart';

/// Traffic reports from the Autobahn API of the federal government (no key).
///
/// Only the motorways of the route are asked for, each list is kept for
/// [cacheTtl], failures are retried with growing pauses and at most
/// [maxParallel] requests run at once. Only the motorway number is sent.
class TrafficService {
  static const baseUrl = 'https://verkehr.autobahn.de/o/autobahn';
  static const _firstBackoff = Duration(seconds: 30);
  static const _maxBackoff = Duration(minutes: 3);

  final http.Client _client;
  final DateTime Function() _now;
  final Duration cacheTtl;
  final int maxParallel;
  final Duration timeout;

  final _cache = <String, _Cached>{};
  final _failures = <String, _Failure>{};
  final _running = <String, Future<_Outcome>>{};
  final _waiting = <Completer<void>>[];
  var _active = 0;

  TrafficService({
    http.Client? client,
    DateTime Function()? now,
    this.cacheTtl = const Duration(minutes: 2),
    this.maxParallel = 3,
    this.timeout = const Duration(seconds: 10),
  }) : _client = BoundedClient(client ?? http.Client()),
       _now = now ?? DateTime.now;

  /// Reports on [route]. Never throws: what could not be loaded is named in
  /// [TrafficReport.failedRoads], older data of the same list is used then.
  Future<TrafficReport> reportFor(RouteResult route) async {
    final roads = motorwaysOnRoute(route);
    if (roads.isEmpty) return const TrafficReport();
    final outcomes = await Future.wait([
      for (final road in roads)
        for (final feed in TrafficFeed.values) _load(road, feed),
    ]);
    final events = [for (final o in outcomes) ...o.events];
    final failed = <String>{
      for (final o in outcomes)
        if (o.failed) o.road,
    };
    final times = [
      for (final o in outcomes)
        if (o.fetched != null) o.fetched!,
    ];
    return TrafficReport(
      roads: roads,
      events: reportsOnRoute(events, route),
      failedRoads: roads.where(failed.contains).toList(),
      updated: times.isEmpty
          ? null
          : times.reduce((a, b) => a.isBefore(b) ? a : b),
      warningsAt: {
        for (final o in outcomes)
          if (o.feed == TrafficFeed.warning && o.fetched != null) o.road: o.fetched!,
      },
    );
  }

  Future<_Outcome> _load(String road, TrafficFeed feed) {
    final key = '$road/${feed.name}';
    final cached = _cache[key];
    if (cached != null && _now().difference(cached.fetched) < cacheTtl) {
      return Future.value(_Outcome(road, feed, cached.events, cached.fetched, false));
    }
    final failure = _failures[key];
    if (failure != null && _now().isBefore(failure.retryAt)) {
      return Future.value(
        _Outcome(road, feed, cached?.events ?? const [], cached?.fetched, true),
      );
    }
    return _running.putIfAbsent(key, () async {
      try {
        return await _fetch(road, feed, key);
      } finally {
        _running.remove(key);
      }
    });
  }

  Future<_Outcome> _fetch(String road, TrafficFeed feed, String key) async {
    await _acquire();
    try {
      final res = await _client
          .get(
            Uri.parse('$baseUrl/$road/services/${feed.name}'),
            headers: {'User-Agent': ApiConfig.userAgent},
          )
          .timeout(timeout);
      if (res.statusCode != 200) {
        throw http.ClientException('Status ${res.statusCode}');
      }
      final events = parseTrafficFeed(utf8.decode(res.bodyBytes), feed, road);
      final now = _now();
      _cache[key] = _Cached(events, now);
      _failures.remove(key);
      return _Outcome(road, feed, events, now, false);
    } catch (_) { // noted as failed: older events are shown and requests pause
      final count = (_failures[key]?.count ?? 0) + 1;
      final pause = _firstBackoff * math.pow(2, count - 1).toInt();
      _failures[key] = _Failure(
        count,
        _now().add(pause > _maxBackoff ? _maxBackoff : pause),
      );
      final old = _cache[key];
      return _Outcome(road, feed, old?.events ?? const [], old?.fetched, true);
    } finally {
      _release();
    }
  }

  Future<void> _acquire() async {
    if (_active < maxParallel) {
      _active++;
      return;
    }
    final turn = Completer<void>();
    _waiting.add(turn);
    await turn.future;
  }

  void _release() {
    if (_waiting.isEmpty) {
      _active--;
    } else {
      _waiting.removeAt(0).complete();
    }
  }
}

class _Cached {
  final List<TrafficEvent> events;
  final DateTime fetched;
  const _Cached(this.events, this.fetched);
}

class _Failure {
  final int count;
  final DateTime retryAt;
  const _Failure(this.count, this.retryAt);
}

class _Outcome {
  final String road;
  final TrafficFeed feed;
  final List<TrafficEvent> events;
  final DateTime? fetched;
  final bool failed;
  const _Outcome(this.road, this.feed, this.events, this.fetched, this.failed);
}
