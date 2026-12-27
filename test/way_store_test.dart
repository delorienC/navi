import 'dart:async';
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

class _MemoryDir implements WayDir {
  final Map<String, String> files = {};
  final Map<String, int> _order = {};
  bool failWrites = false;
  int _n = 0;
  int get total => files.values.fold(0, (a, t) => a + t.length);
  @override
  Future<String?> read(String name) async => files[name];
  @override
  Future<void> write(String name, String text) async {
    if (failWrites) throw Exception('disk full');
    files[name] = text;
    _order[name] = ++_n;
  }

  @override
  Future<void> delete(String name) async => files.remove(name);
  @override
  Future<List<(String, int, DateTime)>> list() async => [
    for (final e in files.entries) (e.key, e.value.length, DateTime(2026).add(Duration(seconds: _order[e.key]!))),
  ];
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

http.Response _answer(List<Map<String, dynamic>> ways) => http.Response(jsonEncode({'elements': ways}), 200);

void main() {
  late _MemoryDir file;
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
    store: store ?? WayStore(dir: file),
  );

  // Two routes along the same road: A from lon 8.000, B starts further east.
  final routeA = [const LatLng(50.005, 8.002), const LatLng(50.005, 8.030)];
  final routeB = [const LatLng(50.005, 8.020), const LatLng(50.005, 8.060)];

  setUp(() {
    file = _MemoryDir();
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
      expect(
        'way(${s.toStringAsFixed(5)},${w.toStringAsFixed(5)}'.allMatches(body).length,
        cellsA.contains(c) ? 0 : 1,
        reason: c,
      );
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
    final store = WayStore(dir: file);
    await expectLater(service(store: store).waysAlong(routeA), throwsA(isA<OverpassException>()));
    expect(store.cellCount, 0);
    expect(file.files, isEmpty);
    server = (_) => http.Response('{"elements":[],"remark":"runtime error: timed out"}', 200);
    await expectLater(service(store: store).waysAlong(routeA), throwsA(isA<OverpassException>()));
    expect(store.cellCount, 0);
  });

  test('a stretch counts as saved only when loaded completely', () async {
    // More than one request is needed; the second one fails.
    final wide = [const LatLng(50.005, 8.002), const LatLng(50.005, 8.30)];
    var n = 0;
    server = (_) => ++n == 1 ? _answer([_way(1, 8.0, 8.4, maxspeed: '70')]) : http.Response('', 500);
    final store = WayStore(dir: file);
    final err = await service(store: store)
        .waysAlong(wide)
        .then<OverpassException?>((_) => null, onError: (Object e) => e as OverpassException);
    expect(err, isNotNull);
    expect(err!.found, isNotEmpty); // what is known is used
    expect(store.cellCount, OverpassService.cellsPerRequest);
    asked.clear();
    n = 5; // the server works again: only the missing cells are asked for
    server = (_) => _answer([_way(1, 8.0, 8.4, maxspeed: '70')]);
    await service(store: WayStore(dir: file)).waysAlong(wide);
    final fresh = WayCells.along(wide).length - OverpassService.cellsPerRequest;
    final asks = Uri.decodeQueryComponent(asked.map((r) => r.body).join()).split('way(').length - 1;
    expect(asks, fresh);
  });

  test('a broken file never disturbs: it counts as empty and is replaced', () async {
    final cells = WayCells.along(routeA);
    for (final bad in ['', 'not json', '[]', '{"v":1}', '{"v":2,"t":1,"ways":[]}', '{"v":1,"t":"x","ways":[]}']) {
      file.files.clear();
      for (final c in cells) {
        file.files['c_$c.json'] = bad;
      }
      final ways = await service(store: WayStore(dir: file)).waysAlong(routeA);
      expect(ways, isNotEmpty, reason: bad);
    }
  });

  test('one broken road in a file does not spoil the others', () async {
    await service().waysAlong(routeA);
    for (final name in file.files.keys.toList()) {
      final json = jsonDecode(file.files[name]!) as Map<String, dynamic>;
      (json['ways'] as List).add('garbage');
      file.files[name] = jsonEncode(json);
    }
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
    final store = WayStore(dir: file, limit: 1000);
    final s = service(store: store);
    for (var i = 0; i < 6; i++) {
      clock = clock.add(const Duration(hours: 1));
      final line = [LatLng(50.005, 8.002 + i * 0.015), LatLng(50.005, 8.003 + i * 0.015)];
      server = (_) => _answer([_way(100 + i, 8.002 + i * 0.015, 8.003 + i * 0.015, maxspeed: '50')]);
      await s.waysAlong(line);
    }
    expect(file.total, lessThanOrEqualTo(1000));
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
    expect(file.files.values.join(), isNot(contains('Hauptstrasse')));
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

  group('a request that is too big or too slow', () {
    // 25 km east along the road: far more than 12 cells.
    final wide = [const LatLng(50.005, 8.002), const LatLng(50.005, 8.30)];
    final cells = WayCells.along(wide).length;

    int cellsIn(http.Request r) => 'way('.allMatches(Uri.decodeQueryComponent(r.body)).length;

    test('is tried once more in two halves; the whole stretch is saved', () async {
      server = (r) => cellsIn(r) > 6
          ? http.Response('{"elements":[],"remark":"runtime error: Query timed out"}', 200)
          : _answer([_way(1, 8.0, 8.4, maxspeed: '70')]);
      final store = WayStore(dir: file);
      final ways = await service(store: store).waysAlong(wide);
      expect(ways, isNotEmpty);
      expect(store.cellCount, cells);
      expect(asked.where((r) => cellsIn(r) > 6), hasLength(cells > 12 ? 2 : 1));
    });

    test('a timeout is split as well', () async {
      var n = 0;
      final s = OverpassService(
        client: MockClient((r) async {
          asked.add(r);
          if (cellsIn(r) > 6) await Completer<void>().future;
          n++;
          return _answer([_way(1, 8.0, 8.4, maxspeed: '70')]);
        }),
        endpoints: const ['https://a.example/api/interpreter'],
        minGap: Duration.zero,
        timeout: const Duration(milliseconds: 20),
        now: () => clock,
        store: WayStore(dir: file),
      );
      await s.waysAlong(wide);
      expect(n, greaterThan(1));
    });

    test('a half that fails again is not split further', () async {
      server = (_) => http.Response('{"elements":[],"remark":"runtime error: Query timed out"}', 200);
      await expectLater(service().waysAlong(wide), throwsA(isA<OverpassException>()));
      // 12 cells, then 6, then nothing more
      expect(asked.map(cellsIn).take(2), [12, 6]);
      expect(asked.length, 2);
    });

    for (final failure in <String, http.Response Function()>{
      'a busy server (503)': () => http.Response('', 503),
      'too many requests (429)': () => http.Response('', 429),
      'an error 500': () => http.Response('', 500),
    }.entries) {
      test('${failure.key} is not split', () async {
        server = (_) => failure.value();
        await expectLater(service().waysAlong(wide), throwsA(isA<OverpassException>()));
        expect(asked, hasLength(1));
      });
    }

    test('no connection is not split', () async {
      server = (_) => throw Exception('no network');
      await expectLater(service().waysAlong(wide), throwsA(isA<OverpassException>()));
      expect(asked, hasLength(1));
    });
  });

  group('cells that the route only brushes', () {
    test('a cell more than 25 m away is not asked for', () async {
      // the cell border is at latitude 50.01
      final far = WayCells.along([const LatLng(50.0095, 8.002), const LatLng(50.0095, 8.003)]);
      expect(far.every((c) => c.startsWith('5000_')), isTrue, reason: '$far');
    });

    test('a cell within 25 m is asked for, a road there could be matched', () async {
      final near = WayCells.along([const LatLng(50.0099, 8.002), const LatLng(50.0099, 8.003)]);
      expect(near.any((c) => c.startsWith('5001_')), isTrue, reason: '$near');
    });
  });

  test('big data never keeps the app busy for long (about 20 MB)', () async {
    // 40 cells of about 500 KB each, written and read again.
    final dir = _MemoryDir();
    final store = WayStore(dir: dir);
    List<RawWay> cellWays(int cell) => [
      for (var i = 0; i < 2500; i++)
        RawWay(
          cell * 10000 + i,
          [
            for (var k = 0; k < 20; k++)
              LatLng(
                50.001 + cell * 0.01 + (i % 100) * 0.00008 + k * 0.000001,
                8.001 + (i ~/ 100) * 0.0005 + k * 0.00002,
              ),
          ],
          {'highway': 'residential', 'maxspeed': '30'},
        ),
    ];
    var worst = Duration.zero;
    var last = Stopwatch()..start();
    final ticker = Timer.periodic(const Duration(milliseconds: 1), (_) {
      if (last.elapsed > worst) worst = last.elapsed;
      last = Stopwatch()..start();
    });
    final cellKeys = <String>[];
    for (var c = 0; c < 40; c++) {
      final key = WayCells.keyOf(50.005 + c * 0.01, 8.005);
      cellKeys.add(key);
      await store.put([key], cellWays(c), clock);
    }
    expect(dir.total, inInclusiveRange(15 * 1024 * 1024, WayStore.maxBytes)); // the limit held
    final again = WayStore(dir: dir);
    await again.load(cellKeys);
    ticker.cancel();
    expect(again.cellCount, greaterThan(20));
    // ignore: avoid_print
    print(
      'longest stop of the app while saving and reading ${dir.total ~/ (1024 * 1024)} MB: ${worst.inMilliseconds} ms',
    );
    expect(worst, lessThan(const Duration(milliseconds: 150)));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
