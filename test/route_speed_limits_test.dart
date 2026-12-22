import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/route_speed_limits.dart';
import 'package:navi/services/speed_limit.dart';

import 'speed_fixtures.dart';

void main() {
  late int requests;

  RouteSpeedLimits limits(List<LatLng> route, http.Response Function(int n) answer) =>
      RouteSpeedLimits(
        route,
        service: OverpassService(
          client: MockClient((r) async => answer(++requests)),
          endpoints: const ['https://a.example/api/interpreter'],
          minGap: Duration.zero,
        ),
      );

  // About 150 km on a straight line: needs several pieces.
  final longRoute = [for (var i = 0; i <= 150; i++) LatLng(50.005, 8 + i * 0.0105)];

  setUp(() => requests = 0);

  test('a short route is one request, then answers come from memory', () async {
    final l = limits(a66Route(), (_) => fixtureResponse('overpass_a66.json', 200));
    await l.load();
    expect(l.status.value, SpeedLimitLoad.done);
    expect(requests, 1);
    final route = a66Route();
    for (var i = 0; i < 30; i++) {
      l.update(route[i], 280);
    }
    expect(requests, 1);
    expect(l.update(route[30], 280), isNot(SpeedLimit.unknown));
  });

  test('a long route needs a few requests, not one per point', () async {
    final l = limits(longRoute, (_) => http.Response('{"elements":[]}', 200));
    await l.load();
    expect(requests, inInclusiveRange(6, 14)); // map cells of about 1 km, 12 per request
    expect(l.status.value, SpeedLimitLoad.done);
  });

  test('a failed piece leaves the status partial', () async {
    final l = limits(longRoute, (n) => n == 2 ? http.Response('', 500) : http.Response('{"elements":[]}', 200));
    await l.load();
    expect(l.status.value, SpeedLimitLoad.partial);
  });

  test('nothing loaded means failed, and no limit is ever invented', () async {
    final l = limits(a66Route(), (_) => fixtureResponse('overpass_busy_502.txt', 502));
    await l.load();
    expect(l.status.value, SpeedLimitLoad.failed);
    final p = a66Route()[10];
    l.update(p, 280);
    expect(l.update(p, 280), SpeedLimit.unknown);
  });

  test('after a 429 no further piece is requested', () async {
    final l = limits(longRoute, (_) => http.Response('', 429));
    await l.load();
    expect(requests, 1);
    expect(l.status.value, SpeedLimitLoad.failed);
  });

  test('cancelling stops loading', () async {
    late RouteSpeedLimits l;
    l = limits(longRoute, (_) {
      l.cancel();
      return http.Response('{"elements":[]}', 200);
    });
    await l.load();
    expect(requests, 1);
    expect(l.status.value, SpeedLimitLoad.loading);
  });

  test('loading twice does not repeat requests', () async {
    final l = limits(a66Route(), (_) => fixtureResponse('overpass_a66.json', 200));
    await l.load();
    await l.load();
    expect(requests, 1);
  });
}
