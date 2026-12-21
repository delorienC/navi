import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/speed_way.dart';

/// Real Overpass answers saved in test/fixtures.
String fixtureText(String name) => File('test/fixtures/$name').readAsStringSync();

List<SpeedWay> fixtureWays(String name) => OverpassService.parse(fixtureText(name));

/// The route (A 66 near Frankfurt) the A 66 answer was fetched for.
List<LatLng> a66Route() => [
      for (final p in jsonDecode(fixtureText('route_a66.json')) as List)
        LatLng((p['lat'] as num).toDouble(), (p['lon'] as num).toDouble())
    ];

/// A fixture as an HTTP answer (UTF-8, like the real server sends it).
http.Response fixtureResponse(String name, [int status = 200]) =>
    http.Response.bytes(utf8.encode(fixtureText(name)), status);
