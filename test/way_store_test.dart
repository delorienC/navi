import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/route_speed_limits.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/way_cells.dart';
import 'package:navi/services/way_store.dart';

import 'speed_fixtures.dart';

class _MemoryFile implements WayFile {
  String? text;
  bool failWrites = false;
  int writes = 0;
  @override
  Future<String?> read() async => text;
  @override
  Future<void> write(String t) async {
    if (failWrites) throw Exception('disk full');
    writes++;
    text = t;
  }
}

/// A road along latitude 50.005 from lon [from] to [to].
Map<String, dynamic> _way(int id, double from, double to, {String? maxspeed}) => {
  'type': 'way',
  'id': id,
  'tags': {'highway': 'primary', 'maxspeed': ?maxspeed},
  'geometry': [
    for (var i = 0; i <= 10; i++) {'lat': 50.005, 'lon': from + (to - from) * i / 10},
  ],
};

http.Response _answer(List<Map<String, dynamic>> ways) =>
    http.Response(jsonEncode({'elements': ways}), 200);

void main() {
  late _MemoryFile file;
  late DateTime clock;
  late List<http.Request> asked;
  late http.Response Function(http.Request) server;

  OverpassService service({WayStore? store}) => OverpassService(
    client: MockClient((r) async {
      asked.add(r);
      return server(r);
    }),
    endpoints: const ['https://a.example/api/interpreter'],
    minGap: Duration.zero,
    now: () => clock,
    store: store ?? WayStore(file: file),
  );

  // Two routes along the same road: A from lon 8.000, B starts further east.
  final routeA = [const LatLng(50.005, 8.002), const LatLng(50.005, 8.030)];
  final routeB = [const LatLng(50.005, 8.020), const LatLng(50.005, 8.060)];

  setUp(() {
    file = _MemoryFile();
    clock = DateTime(2026, 12, 22, 9);
    asked = [];
    server = (_) => _answer([_way(1, 8.0, 8.1, maxspeed: '70')]);
  });

  test('the second drive needs no network and no waiting (also after a restart)', () async {
    await service().waysAlong(routeA);
    expect(asked, isNotEmpty);
    asked.clear();
    server = (_) => throw Exception('no network');
    final ways = await service().waysAlong(routeA); // new store reads the file
    expect(asked, isEmpty);
    expect(ways.single.forward, const SpeedLimit.kmh(70));
  });

  test('another route uses the common part and asks only for the missing cells', () async {
    await service().waysAlong(routeA);
    asked.clear();
    final ways = await service().waysAlong(routeB);
    final cellsA = WayCells.along(routeA), cellsB = WayCells.along(routeB);
    expect(asked, hasLength(1));
    final body = Uri.decodeQueryComponent(asked.single.body);
    for (final c in cellsB) {
      final (s, w, _, _) = WayCells.bounds(c);
      expect('way(${s.toStringAsFixed(5)},${w.toStringAsFixed(5)}'.allMatches(body).length,
          cellsA.contains(c) ? 0 : 1, reason: c);
    }
    expect(ways, isNotEmpty);
  });

  test('older than 30 days is loaded again; a dropped limit is gone', () async {
    await service().waysAlong(routeA);
    server = (_) => _answer([_way(1, 8.0, 8.1)]); // no maxspeed any more
    clock = clock.add(const Duration(days: 31));
    final ways = await service().waysAlong(routeA);
    expect(ways.single.forward, SpeedLimit.unknown);
    clock = clock.add(const Duration(days: 1));
    asked.clear();
    await service().waysAlong(routeA);
    expect(asked, isEmpty);
  });

  test('older than 30 days without network: the old data stays valid', () async {
    await service().waysAlong(routeA);
    clock = clock.add(const Duration(days: 90));
    server = (_) => throw Exception('no network');
    final ways = await service().waysAlong(routeA);
    expect(ways.single.forward, const SpeedLimit.kmh(70));
  });

  test('an old stretch is not asked for again while every server is down', () async {
    final s = service();
    await s.waysAlong(routeA);
    clock = clock.add(const Duration(days: 40));
    server = (_) => http.Response('', 503);
    await s.waysAlong(routeA);
    final before = asked.length;
    await s.waysAlong(routeA);
    expect(asked.length, before);
  });

  test('the error page of a busy server (HTTP 200) is never saved as "no limit"', () async {
    server = (_) => fixtureResponse('overpass_runtime_error.html', 200);
    final store = WayStore(file: file);
    await expectLater(service(store: store).waysAlong(routeA), throwsA(isA<OverpassException>()));
    expect(store.cellCount, 0);
    expect(file.text, isNull);
    server = (_) => http.Response('{"elements":[],"remark":"runtime error: timed out"}', 200);
    await expectLater(service(store: store).waysAlong(routeA), throwsA(isA<OverpassException>()));
    expect(store.cellCount, 0);
  });

  test('a stretch counts as saved only when loaded completely', () async {
    // More than one request is needed; the second one fails.
    final wide = [const LatLng(50.005, 8.002), const LatLng(50.005, 8.30)];
    var n = 0;
    server = (_) => ++n == 1 ? _answer([_way(1, 8.0, 8.4, maxspeed: '70')]) : http.Response('', 500);
    final store = WayStore(file: file);
    final err = await service(store: store)
        .waysAlong(wide)
        .then<OverpassException?>((_) => null, onError: (Object e) => e as OverpassException);
    expect(err, isNotNull);
    expect(err!.found, isNotEmpty); // what is known is used
    expect(store.cellCount, OverpassService.cellsPerRequest);
    asked.clear();
    n = 5; // the server works again: only the missing cells are asked for
    server = (_) => _answer([_way(1, 8.0, 8.4, maxspeed: '70')]);
    await service(store: WayStore(file: file)).waysAlong(wide);
    final fresh = WayCells.along(wide).length - OverpassService.cellsPerRequest;
    final asks = Uri.decodeQueryComponent(asked.map((r) => r.body).join()).split('way(').length - 1;
    expect(asks, fresh);
  });

  test('a broken file never disturbs: it counts as empty and is replaced', () async {
    for (final bad in ['', 'not json', '[]', '{"v":1}', '{"v":1,"cells":{"1_1":[1,[7]]},"ways":{}}', '{"v":2}']) {
      file.text = bad;
      final store = WayStore(file: file);
      final ways = await service(store: store).waysAlong(routeA);
      expect(ways, isNotEmpty, reason: bad);
    }
    expect(WayStore(file: file)..ensureLoaded(), isNotNull);
  });

  test('one broken road in the file does not spoil the others', () async {
    await service().waysAlong(routeA);
    final json = jsonDecode(file.text!) as Map<String, dynamic>;
    (json['ways'] as Map<String, dynamic>)['999'] = 'garbage';
    file.text = jsonEncode(json);
    asked.clear();
    final ways = await service().waysAlong(routeA);
    expect(asked, isEmpty);
    expect(ways, isNotEmpty);
  });

  test('a disk that cannot be written does not stop the drive', () async {
    file.failWrites = true;
    final ways = await service().waysAlong(routeA);
    expect(ways, isNotEmpty);
  });

  test('the size is limited, the oldest cells go first', () async {
    final store = WayStore(file: file, limit: 1000);
    final s = service(store: store);
    for (var i = 0; i < 6; i++) {
      clock = clock.add(const Duration(hours: 1));
      final line = [LatLng(50.005, 8.002 + i * 0.015), LatLng(50.005, 8.003 + i * 0.015)];
      server = (_) => _answer([_way(100 + i, 8.002 + i * 0.015, 8.003 + i * 0.015, maxspeed: '50')]);
      await s.waysAlong(line);
    }
    expect(file.text!.length, lessThanOrEqualTo(1000));
    expect(store.cellCount, lessThan(6));
    final oldest = WayCells.keyOf(50.005, 8.002);
    final newest = WayCells.keyOf(50.005, 8.002 + 5 * 0.015);
    expect(store.fetchedAt(oldest), isNull);
    expect(store.fetchedAt(newest), isNotNull);
  });

  test('only the tags the app needs are saved', () async {
    server = (_) => _answer([
      {
        ..._way(1, 8.0, 8.1, maxspeed: '70'),
        'tags': {'highway': 'primary', 'maxspeed': '70', 'name': 'Hauptstrasse', 'ref': 'B 3'},
      },
    ]);
    await service().waysAlong(routeA);
    expect(file.text, isNot(contains('Hauptstrasse')));
  });

  test('a whole second drive without network shows the limits (a real answer)', () async {
    final route = a66Route();
    server = (_) => fixtureResponse('overpass_a66.json', 200);
    final first = RouteSpeedLimits(route, service: service());
    await first.load();
    expect(first.status.value, SpeedLimitLoad.done);
    asked.clear();
    server = (_) => throw Exception('no network');
    final second = RouteSpeedLimits(route, service: service());
    await second.load();
    expect(asked, isEmpty);
    expect(second.status.value, SpeedLimitLoad.done);
    for (var i = 0; i < 30; i++) {
      second.update(route[i], 280);
    }
    expect(second.update(route[30], 280), isNot(SpeedLimit.unknown));
  });
}
