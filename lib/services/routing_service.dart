import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../route_wish.dart';
import '../texts_errors.dart';
import 'api_config.dart';
import 'bounded_client.dart';
import '../texts_local_route.dart';
import '../texts_road_data.dart';
import 'geo_math.dart';
import 'motorbike_bans.dart';
import 'offline_router.dart';
import 'roundabout_angle.dart';

class RoutingException implements Exception {
  final String message;

  /// True when no server could be reached at all (as opposed to a refusal).
  final bool unreachable;

  /// True when the server does not answer properly, so the phone may calculate
  /// the route itself.
  final bool down;

  /// For the driver: why the phone could not help, too.
  final String? note;
  RoutingException(this.message, {this.unreachable = false, bool down = false, this.note}) : down = down || unreachable;
  @override
  String toString() => message;
}

/// Asks OSRM for routes.
class RoutingService {
  final http.Client _client;

  /// Calculates on the phone when the servers do not answer; null: never.
  final OfflineRouter? localRouter;

  /// How long the servers have before the phone calculates itself.
  final Duration patience;

  /// How many seconds longer a route of the servers takes, for what they do not know.
  double Function(RouteResult route)? delay;

  RoutingService({http.Client? client, this.localRouter, this.patience = const Duration(seconds: 4)})
    : _client = BoundedClient(client ?? http.Client());

  static String _profilePath(TravelMode mode) => switch (mode) {
    TravelMode.car || TravelMode.motorbike => 'routed-car',
    TravelMode.bike => 'routed-bike',
    TravelMode.foot => 'routed-foot',
  };

  Future<List<RouteResult>> route(
    LatLng from,
    LatLng to, {
    TravelMode mode = TravelMode.car,
    bool alternatives = true,
    double? startBearing,
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
  }) =>
      routeWithin(from, to, mode: mode, alternatives: alternatives, startBearing: startBearing, via: via, avoid: avoid);

  /// Like [route], and the start direction may differ by [bearingRange]
  /// degrees at most (60 for a normal reroute, less to forbid turning round).
  /// Only the phone can keep clear of the places [avoid]; the servers cannot.
  Future<List<RouteResult>> routeWithin(
    LatLng from,
    LatLng to, {
    TravelMode mode = TravelMode.car,
    bool alternatives = true,
    double? startBearing,
    int bearingRange = 60,
    List<LatLng> via = const [],
    List<LatLng> avoid = const [],
  }) async {
    if (mode == TravelMode.motorbike) {
      return _byMotorbike(
        from,
        to,
        alternatives: alternatives,
        startBearing: startBearing,
        bearingRange: bearingRange,
        via: via,
        avoid: avoid,
      );
    }
    final server = _ask(
      from,
      to,
      mode: mode,
      alternatives: alternatives,
      startBearing: startBearing,
      bearingRange: bearingRange,
      via: via,
    );
    final local = localRouter;
    if (local == null) return server;
    try {
      return await server.timeout(patience);
    } on TimeoutException {
      // still asked; the phone calculates meanwhile
    } on RoutingException catch (e) {
      if (!e.down) rethrow;
    }
    var note = LocalRouteTexts.onlyCar;
    if (mode == TravelMode.car) {
      final answer = await local.route(
        from,
        to,
        via: via,
        avoid: avoid,
        startBearing: startBearing,
        bearingRange: bearingRange,
      );
      final route = answer.route;
      if (route != null) return [route];
      note = !answer.outside
          ? LocalRouteTexts.failed
          : ApiConfig.roadDataBase.isEmpty
          ? RoadDataTexts.notOnPhone
          : '${RoadDataTexts.notOnPhone} ${RoadDataTexts.notOnPhoneHint}';
    }
    try {
      return await server;
    } on RoutingException catch (e) {
      throw RoutingException(e.message, unreachable: e.unreachable, note: e.down ? note : null);
    }
  }

  /// For a caller that asks the phone itself: the servers' answer alone (by
  /// motorbike as [route], which knows the closed roads).
  Future<List<RouteResult>> fromServers(LatLng from, LatLng to, {required TravelMode mode, double? startBearing}) =>
      mode == TravelMode.motorbike
      ? route(from, to, mode: mode, startBearing: startBearing)
      : _ask(from, to, mode: mode, alternatives: true, startBearing: startBearing, bearingRange: 60, via: const []);

  /// As by car, without the roads closed to motorbikes. The servers do not know
  /// them: where all their routes run along one, the phone looks for another.
  Future<List<RouteResult>> _byMotorbike(
    LatLng from,
    LatLng to, {
    required bool alternatives,
    required double? startBearing,
    required int bearingRange,
    required List<LatLng> via,
    required List<LatLng> avoid,
  }) async {
    final found = await routeWithin(
      from,
      to,
      alternatives: alternatives,
      startBearing: startBearing,
      bearingRange: bearingRange,
      via: via,
      avoid: avoid,
    );
    final closed = await _closed(from, to);
    final open = [
      for (final r in found)
        if (!MotorbikeBans.onto(r, closed)) r,
    ];
    if (open.isNotEmpty || via.isNotEmpty) return open.isEmpty ? found : open;
    final own =
        await localRouter?.wished(
          from,
          to,
          const [RouteWish.fastest],
          heading: startBearing,
          avoid: avoid,
          closed: closed,
        ) ??
        const [];
    return own.isEmpty ? found : [own.first.copyWith(offline: found.first.offline)];
  }

  static Future<List<List<LatLng>>> _closed(LatLng from, LatLng to) async =>
      (await MotorbikeBans.load())?.around(from, to, DateTime.now()) ?? const [];

  /// Whether the phone can be asked with [wished].
  bool get canWish => localRouter != null;

  /// The phone's best route for each of [wishes]; empty if it cannot do it.
  /// [keep]: what was left of the scenic route when the car left it.
  Future<List<RouteResult>> wished(
    LatLng from,
    LatLng to,
    List<RouteWish> wishes, {
    double? heading,
    List<LatLng> avoid = const [],
    List<List<LatLng>> refused = const [],
    List<LatLng> back = const [],
    List<LatLng> keep = const [],
    TravelMode mode = TravelMode.car,
  }) async =>
      await localRouter?.wished(
        from,
        to,
        wishes,
        heading: heading,
        avoid: avoid,
        refused: refused,
        back: back,
        closed: mode == TravelMode.motorbike ? await _closed(from, to) : const [],
        keep: keep,
      ) ??
      const [];

  /// All of the phone's routes to choose from (see [OfflineRouter.options]).
  Stream<List<RouteResult>> options(LatLng from, LatLng to, {TravelMode mode = TravelMode.car}) async* {
    final closed = mode == TravelMode.motorbike ? await _closed(from, to) : const <List<LatLng>>[];
    yield* localRouter?.options(from, to, closed: closed) ?? const Stream.empty();
  }

  /// The way along the places of each of [targets], in their order, null where
  /// there is none: from the phone at once, else one after the other from the
  /// servers, to the last place of each.
  Future<List<RouteResult?>> toEach(
    LatLng from,
    List<List<LatLng>> targets, {
    TravelMode mode = TravelMode.car,
    double? heading,
  }) async {
    final closed = mode == TravelMode.motorbike && targets.isNotEmpty
        ? await _closed(from, targets.first.last)
        : const <List<LatLng>>[];
    final own = await localRouter?.toEach(from, targets, heading: heading, closed: closed);
    if (own != null && own.any((r) => r != null)) return own;
    final out = <RouteResult?>[];
    for (final t in targets) {
      try {
        out.add(
          (await _ask(
            from,
            t.last,
            mode: mode,
            alternatives: false,
            startBearing: heading,
            bearingRange: 60,
            via: const [],
          )).first,
        );
      } on RoutingException catch (e) {
        if (e.down) return [...out, for (var i = out.length; i < targets.length; i++) null];
        out.add(null);
      }
    }
    return out;
  }

  Future<List<RouteResult>> _ask(
    LatLng from,
    LatLng to, {
    required TravelMode mode,
    required bool alternatives,
    required double? startBearing,
    required int bearingRange,
    required List<LatLng> via,
  }) async {
    final stops = [from, ...via, to];
    final coords = stops.map((p) => '${p.longitude},${p.latitude}').join(';');
    final query = <String, String>{
      'overview': 'full',
      'geometries': 'geojson',
      'steps': 'true',
      // OSRM gives no alternatives for a route with stops in between.
      'alternatives': alternatives && via.isEmpty ? 'true' : 'false',
    };
    if (startBearing != null) {
      // Prefers routes in the driving direction (matters for a new route on the way).
      query['bearings'] = '${startBearing.round() % 360},$bearingRange${';' * (stops.length - 1)}';
    }
    final urls = [
      Uri.parse('${ApiConfig.routingBase}/${_profilePath(mode)}/route/v1/driving/$coords')
          .replace(queryParameters: query),
      if (mode == TravelMode.car)
        Uri.parse('${ApiConfig.routingFallback}/route/v1/driving/$coords').replace(queryParameters: query),
    ];

    Object? lastError;
    for (final url in urls) {
      try {
        final res = await _client
            .get(url, headers: {'User-Agent': ApiConfig.userAgent})
            .timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) {
          lastError = res.statusCode == 400 && _saysNoRoute(res.bodyBytes)
              ? RoutingException(ErrorTexts.noRoute)
              : RoutingException(
                  ErrorTexts.routingStatus(res.statusCode),
                  down: res.statusCode >= 500 || res.statusCode == 429,
                );
          continue;
        }
        return _delayed(parseOsrm(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>, mode));
      } on RoutingException catch (e) {
        lastError = e;
      } catch (e) {
        lastError = RoutingException(ErrorTexts.noRoutingServer, unreachable: true);
      }
    }
    throw lastError ?? RoutingException(ErrorTexts.routeFailed);
  }

  /// [routes] with the time they really take, the fastest first.
  List<RouteResult> _delayed(List<RouteResult> routes) {
    final by = [for (final r in routes) delay?.call(r) ?? 0.0];
    if (by.every((d) => d <= 0)) return routes;
    return [for (final (i, r) in routes.indexed) r.copyWith(duration: r.duration + by[i])]
      ..sort((a, b) => a.duration.compareTo(b.duration));
  }

  /// OSRM answers 400 with the reason in the body, also when there is no route.
  static bool _saysNoRoute(List<int> body) {
    try {
      return (jsonDecode(utf8.decode(body)) as Map)['code'] == 'NoRoute';
    } catch (_) {
      return false;
    }
  }

  /// Reads an OSRM answer into routes (public for tests).
  static List<RouteResult> parseOsrm(Map<String, dynamic> json, TravelMode mode) {
    if (json['code'] != 'Ok') {
      final code = json['code'];
      if (code == 'NoRoute') throw RoutingException(ErrorTexts.noRoute);
      throw RoutingException(ErrorTexts.routing(json['message'] ?? code));
    }
    final routes = <RouteResult>[];
    for (final r in (json['routes'] as List)) {
      final coords = (r['geometry']['coordinates'] as List)
          .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
          .toList();
      final cumulative = cumulativeDistances(coords);
      final steps = <RouteStep>[];
      final legs = r['legs'] as List;
      for (var l = 0; l < legs.length; l++) {
        final legSteps = legs[l]['steps'] as List;
        for (var i = 0; i < legSteps.length; i++) {
          // A stop in between is no arrival: drop its "arrive" and "depart".
          if ((l > 0 && i == 0) || (l < legs.length - 1 && i == legSteps.length - 1)) continue;
          final s = legSteps[i];
          final man = s['maneuver'] as Map<String, dynamic>;
          final loc = man['location'] as List;
          steps.add(
            RouteStep(
              maneuver: Maneuver(
                type: man['type'] as String,
                modifier: man['modifier'] as String?,
                exit: (man['exit'] as num?)?.toInt(),
                location: LatLng((loc[1] as num).toDouble(), (loc[0] as num).toDouble()),
              ),
              name: (s['name'] as String?) ?? '',
              ref: (s['ref'] as String?)?.replaceAll(';', ' / '),
              destinations: (s['destinations'] as String?),
              distance: (s['distance'] as num).toDouble(),
              duration: (s['duration'] as num).toDouble(),
            ),
          );
        }
      }
      _assignAlongRoute(steps, coords, cumulative);
      addExitAngles(steps, coords, cumulative);
      routes.add(
        RouteResult(
          points: coords,
          steps: steps,
          distance: (r['distance'] as num).toDouble(),
          duration: (r['duration'] as num).toDouble(),
          mode: mode,
          cumulative: cumulative,
        ),
      );
    }
    if (routes.isEmpty) throw RoutingException(ErrorTexts.noRoute);
    return routes;
  }

  /// Finds where each manoeuvre lies along the line (searching forward).
  static void _assignAlongRoute(List<RouteStep> steps, List<LatLng> pts, List<double> cumulative) {
    var seg = 0;
    for (final step in steps) {
      // Only within a window after the last hit, so loops (the same point twice)
      // are matched rightly.
      final proj = projectOnLine(step.maneuver.location, pts, cumulative, fromSegment: seg, toSegment: seg + 2000);
      step.alongRoute = proj.along;
      seg = proj.segment;
    }
  }
}
