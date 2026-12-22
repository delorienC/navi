import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models.dart';
import 'api_config.dart';
import 'geo_math.dart';

class RoutingException implements Exception {
  final String message;

  /// True when no server could be reached at all (as opposed to a refusal).
  final bool unreachable;
  RoutingException(this.message, {this.unreachable = false});
  @override
  String toString() => message;
}

/// Berechnet Routen über OSRM.
class RoutingService {
  final http.Client _client;
  RoutingService({http.Client? client}) : _client = client ?? http.Client();

  static String _profilePath(TravelMode mode) => switch (mode) {
        TravelMode.car => 'routed-car',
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
  }) => routeWithin(from, to,
      mode: mode, alternatives: alternatives, startBearing: startBearing, via: via);

  /// Like [route], and the start direction may differ by [bearingRange]
  /// degrees at most (60 for a normal reroute, less to forbid turning round).
  Future<List<RouteResult>> routeWithin(
    LatLng from,
    LatLng to, {
    TravelMode mode = TravelMode.car,
    bool alternatives = true,
    double? startBearing,
    int bearingRange = 60,
    List<LatLng> via = const [],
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
      // Bevorzugt Routen in aktueller Fahrtrichtung (wichtig beim Neuberechnen).
      query['bearings'] = '${startBearing.round() % 360},$bearingRange${';' * (stops.length - 1)}';
    }
    final urls = [
      Uri.parse('${ApiConfig.routingBase}/${_profilePath(mode)}/route/v1/driving/$coords')
          .replace(queryParameters: query),
      if (mode == TravelMode.car)
        Uri.parse('${ApiConfig.routingFallback}/route/v1/driving/$coords')
            .replace(queryParameters: query),
    ];

    Object? lastError;
    for (final url in urls) {
      try {
        final res = await _client
            .get(url, headers: {'User-Agent': ApiConfig.userAgent})
            .timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) {
          lastError = RoutingException('Routing-Server antwortet mit ${res.statusCode}');
          continue;
        }
        return parseOsrm(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>, mode);
      } on RoutingException catch (e) {
        lastError = e;
      } catch (e) {
        lastError = RoutingException('Keine Verbindung zum Routing-Server', unreachable: true);
      }
    }
    throw lastError ?? RoutingException('Route konnte nicht berechnet werden');
  }

  /// Wandelt eine OSRM-Antwort in Routen um (öffentlich für Tests).
  static List<RouteResult> parseOsrm(Map<String, dynamic> json, TravelMode mode) {
    if (json['code'] != 'Ok') {
      final code = json['code'];
      if (code == 'NoRoute') throw RoutingException('Keine Route gefunden');
      throw RoutingException('Routing-Fehler: ${json['message'] ?? code}');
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
          steps.add(RouteStep(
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
          ));
        }
      }
      _assignAlongRoute(steps, coords, cumulative);
      routes.add(RouteResult(
        points: coords,
        steps: steps,
        distance: (r['distance'] as num).toDouble(),
        duration: (r['duration'] as num).toDouble(),
        mode: mode,
        cumulative: cumulative,
      ));
    }
    if (routes.isEmpty) throw RoutingException('Keine Route gefunden');
    return routes;
  }

  /// Bestimmt, wo jedes Manöver entlang der Linie liegt (vorwärts suchend).
  static void _assignAlongRoute(
      List<RouteStep> steps, List<LatLng> pts, List<double> cumulative) {
    var seg = 0;
    for (final step in steps) {
      // Nur in einem Fenster ab dem letzten Treffer suchen, damit Schleifen
      // (gleicher Punkt zweimal) richtig zugeordnet werden.
      final proj = projectOnLine(step.maneuver.location, pts, cumulative,
          fromSegment: seg, toSegment: seg + 2000);
      step.alongRoute = proj.along;
      seg = proj.segment;
    }
  }
}
