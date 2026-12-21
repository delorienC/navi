import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/api_config.dart';
import 'package:navi/services/overpass_service.dart';

import 'speed_fixtures.dart';

const _a = 'https://a.example/api/interpreter';
const _b = 'https://b.example/api/interpreter';
const _line = [LatLng(50.1, 8.6), LatLng(50.11, 8.61)];

void main() {
  late List<http.Request> asked;
  late DateTime clock;
  late List<Duration> waited;

  OverpassService service(Future<http.Response> Function(http.Request) answer,
          {Duration timeout = const Duration(seconds: 30)}) =>
      OverpassService(
        client: MockClient((r) {
          asked.add(r);
          return answer(r);
        }),
        endpoints: const [_a, _b],
        timeout: timeout,
        now: () => clock,
        wait: (d) async {
          waited.add(d);
          clock = clock.add(d);
        },
      );

  setUp(() {
    asked = [];
    waited = [];
    clock = DateTime(2026, 12, 21, 12);
  });

  Future<http.Response> ok(http.Request r) async =>
      fixtureResponse('overpass_a66.json', 200);

  test('the community main instance is never used by the app', () {
    expect(ApiConfig.overpassEndpoints.first, contains('private.coffee'));
    expect(ApiConfig.overpassEndpoints.any((e) => e.contains('overpass-api.de')),
        isFalse);
  });

  test('one request returns the ways, with the app user agent', () async {
    final ways = await service(ok).waysAlong(_line);
    expect(ways.length, 77);
    expect(asked.length, 1);
    expect(asked.single.headers['User-Agent'], ApiConfig.userAgent);
    expect(asked.single.body, contains('around%3A30'));
  });

  test('the same stretch is answered from memory for 24 hours', () async {
    final s = service(ok);
    await s.waysAlong(_line);
    clock = clock.add(const Duration(hours: 23));
    await s.waysAlong(_line);
    expect(asked.length, 1);
    clock = clock.add(const Duration(hours: 2));
    await s.waysAlong(_line);
    expect(asked.length, 2);
  });

  test('requests are spaced', () async {
    final s = service(ok);
    await s.waysAlong(_line);
    await s.waysAlong(const [LatLng(51, 9), LatLng(51.1, 9.1)]);
    expect(waited, [const Duration(seconds: 2)]);
  });

  test('a busy server (real 502 text) makes the next instance try', () async {
    final s = service((r) async => r.url.host == 'a.example'
        ? fixtureResponse('overpass_busy_502.txt', 502)
        : ok(r));
    expect((await s.waysAlong(_line)).length, 77);
    expect(asked.map((r) => r.url.host), ['a.example', 'b.example']);
  });

  test('a failing instance is left alone for a minute', () async {
    final s = service((r) async => r.url.host == 'a.example' ? http.Response('', 503) : ok(r));
    await s.waysAlong(_line);
    await s.waysAlong(const [LatLng(51, 9), LatLng(51.1, 9.1)]);
    expect(asked.map((r) => r.url.host), ['a.example', 'b.example', 'b.example']);
    clock = clock.add(const Duration(minutes: 2));
    await s.waysAlong(const [LatLng(52, 9), LatLng(52.1, 9.1)]);
    expect(asked.map((r) => r.url.host).skip(3), ['a.example', 'b.example']);
  });

  test('429 everywhere is reported as rate limited', () async {
    final s = service((r) async => http.Response('', 429));
    await expectLater(
        s.waysAlong(_line), throwsA(isA<OverpassException>().having((e) => e.rateLimited, 'rateLimited', isTrue)));
  });

  test('a 200 page with a runtime error (real answer) counts as failure', () async {
    final s = service((r) async => fixtureResponse('overpass_runtime_error.html', 200));
    await expectLater(s.waysAlong(_line),
        throwsA(isA<OverpassException>().having((e) => e.rateLimited, 'rateLimited', isFalse)));
    expect(asked.length, 2);
  });

  test('broken JSON fails and is not cached', () async {
    var good = false;
    final s = service((r) async => good ? ok(r) : http.Response('{"elements": [', 200));
    await expectLater(s.waysAlong(_line), throwsA(isA<OverpassException>()));
    good = true;
    clock = clock.add(const Duration(minutes: 2));
    expect((await s.waysAlong(_line)).length, 77);
  });

  test('a request that never answers ends with a time limit', () async {
    final s = service((r) => Completer<http.Response>().future,
        timeout: const Duration(milliseconds: 10));
    await expectLater(s.waysAlong(_line), throwsA(isA<OverpassException>()));
    expect(asked.length, 2);
  });
}
