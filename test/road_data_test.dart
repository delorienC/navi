import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/texts_road_data.dart';
import 'package:navi/logic/road_data.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/way_store.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/road_data/phone_network.dart';
import 'package:navi/services/road_data/road_library.dart';
import 'package:navi/services/road_data/road_packs.dart';
import 'package:navi/services/road_data/state_info.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/land_writer.dart';
import 'support/pack_writer.dart';

/// Two states side by side, the border at longitude 9.04.
final states = jsonEncode({
  'v': 1,
  'states': [
    {
      'id': 'hessen',
      'name': 'Hessen',
      'size': 10,
      'outline': [_square(8.0, 9.04)],
    },
    {
      'id': 'bayern',
      'name': 'Bayern',
      'size': 20,
      'outline': [_square(9.035, 11.0)],
    },
    {
      'id': 'sachsen',
      'name': 'Sachsen',
      'size': 30,
      'outline': [_square(11.0, 13.0)],
    },
  ],
});

List<List<double>> _square(double west, double east) => [
  [49.0, west],
  [49.0, east],
  [51.0, east],
  [51.0, west],
];

const inHessen = LatLng(50.005, 9.0), onBorder = LatLng(50.005, 9.037), inBayern = LatLng(50.005, 9.06);

/// A real server on this computer, with ranges like a download host.
class Host {
  late final HttpServer server;
  final files = <String, List<int>>{};
  final asked = <String>[];
  final ranges = <String?>[];
  String date = '2026-12-23';
  int breaks = 0; // so many answers end in the middle
  String? wrongSum; // the file whose checksum in the list is wrong

  Future<String> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      final name = req.uri.pathSegments.last;
      asked.add(name);
      if (name == 'index.json') {
        req.response.write(
          jsonEncode({
            'states': [
              for (final f in files.entries.where((f) => f.key.endsWith('.roads')))
                {
                  'id': f.key.replaceFirst('.roads', ''),
                  'file': f.key,
                  'size': f.value.length,
                  'sha256': f.key == wrongSum ? '0' * 64 : sha256.convert(f.value).toString(),
                  'date': date,
                  if (files[f.key.replaceFirst('.roads', '.land')] case final land?)
                    'land': {
                      'file': f.key.replaceFirst('.roads', '.land'),
                      'size': land.length,
                      'sha256': sha256.convert(land).toString(),
                    },
                },
            ],
          }),
        );
      } else {
        final range = req.headers.value('range');
        ranges.add(range);
        final from = range == null ? 0 : int.parse(range.substring(6, range.length - 1));
        if (range != null) req.response.statusCode = 206;
        final rest = files[name]!.sublist(from);
        if (breaks > 0) {
          breaks--;
          req.response.contentLength = rest.length;
          final socket = await req.response.detachSocket();
          socket.add(rest.sublist(0, rest.length ~/ 2));
          await socket.flush();
          socket.destroy();
          return;
        }
        req.response.add(rest);
      }
      await req.response.close();
    });
    return 'http://127.0.0.1:${server.port}';
  }
}

class Network extends PhoneNetwork {
  bool free = false;
  @override
  Future<bool> unmetered() async => free;
  @override
  Future<void> noBackup(String path) async {}
}

/// A route eastwards along the test road.
Map<String, dynamic> get _east {
  final from = at(0, 0), to = at(0, 3000);
  final line = [
    [from.longitude, from.latitude],
    [to.longitude, to.latitude],
  ];
  Map<String, Object> step(String type, List<double> where, double length) => {
    'maneuver': {'type': type, 'location': where},
    'distance': length,
    'duration': length / 20,
  };
  return {
    'code': 'Ok',
    'routes': [
      {
        'geometry': {'coordinates': line},
        'distance': 3000.0,
        'duration': 150.0,
        'legs': [
          {
            'steps': [step('depart', line.first, 3000), step('arrive', line.last, 0)],
          },
        ],
      },
    ],
  };
}

void main() {
  test('the question before the first load names mobile data and later loads', () {
    expect(RoadDataTexts.consentBody, contains('auch über mobile Daten'));
    expect(RoadDataTexts.consentBody, contains('auch später'));
    expect(RoadDataTexts.consentBody, contains('GitHub sieht deine IP-Adresse'));
  });

  late Directory tmp, folder;
  late Host host;
  late String base, shipped;
  late Network network;
  late RoadLibrary library;
  var now = DateTime(2026, 12, 23);
  final made = <RoadData>[];

  List<int> pack(String date, {String limit = '100', String name = 'Teststraße'}) {
    final path = '${tmp.path}/build';
    writePack(path, [
      TestWay(1, const [(0, 0), (0, 3000)], tags: {'highway': 'primary', 'maxspeed': limit}, name: name),
    ], date: date);
    return File(path).readAsBytesSync();
  }

  RoadData build({String? at}) {
    final data = RoadData(
      base: at ?? base,
      library: library,
      network: network,
      list: () async => states,
      now: () => now,
    );
    made.add(data);
    return data;
  }

  /// Waits until nothing is loaded any more.
  Future<void> idle(RoadData data) async {
    for (var i = 0; i < 500; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      if (data.queue.isEmpty && data.loading == null) return;
      if (data.news?.news == RoadNews.interrupted) return;
    }
    fail('still loading');
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 23);
    tmp = Directory.systemTemp.createTempSync('navi_states');
    folder = Directory('${tmp.path}/states')..createSync();
    shipped = '${tmp.path}/shipped.roads';
    File(shipped).writeAsBytesSync(pack('2026-12-01'));
    library = RoadLibrary(folder: () async => folder, bundled: () async => shipped);
    host = Host();
    base = await host.start();
    host.files['bayern.roads'] = pack('2026-12-23', limit: '120');
    network = Network();
  });

  tearDown(() async {
    for (final d in made) {
      d.dispose();
    }
    made.clear();
    await library.refresh();
    await host.server.close(force: true);
    tmp.deleteSync(recursive: true);
  });

  test('the states of a route in the order reached; the border strip counts for both', () {
    final list = StateInfo.parse(states);
    const far = LatLng(50.005, 12.0);
    expect(statesAlong(list, [inHessen, far], {'hessen'}), ['bayern', 'sachsen']);
    expect(statesAlong(list, [far, inHessen], {}), ['sachsen', 'bayern', 'hessen']);
    expect(statesAlong(list, [inHessen, onBorder], {'hessen'}), isEmpty);
  });

  test('the list that comes with the app knows all states and their places', () {
    final list = StateInfo.parse(File('assets/roads/states.json').readAsStringSync());
    expect(list, hasLength(16));
    // Frankfurt -> Wuerzburg, two public places
    expect(statesAlong(list, const [LatLng(50.107, 8.6635), LatLng(49.7928, 9.939)], {'hessen'}), ['bayern']);
  });

  test('without a base address nothing is loaded, asked or requested', () async {
    final data = build(at: '');
    await data.route([inHessen, inBayern]);
    expect(data.enabled, isFalse);
    expect([...data.question, ...host.asked], isEmpty);
  });

  test(
    'without a base address the states on the phone are known and can be deleted, still without a request',
    () async {
      for (final id in ['bayern', 'hessen', 'sachsen']) {
        File('${folder.path}/$id.roads').writeAsBytesSync(pack('2026-12-01'));
      }
      SharedPreferences.setMockInitialValues({
        'roadData.consent': true,
        'roadData.wanted': ['bayern'],
      });
      final data = build(at: '');
      expect(data.useful, isFalse, reason: 'not looked yet');
      var told = 0;
      data.addListener(() => told++);
      await data.init();
      expect((data.useful, data.present.length, told), (true, 3, 1));
      await data.delete('hessen');
      expect(data.present.keys, unorderedEquals(['bayern', 'sachsen']));
      await data.deleteAll();
      expect((data.useful, folder.listSync().length), (false, 0));
      expect([...data.question, ...data.queue, ...data.offer, ...host.asked], isEmpty);
    },
  );

  test('asks first, requests nothing before the yes, then installs the whole state', () async {
    File('${folder.path}/hessen.roads').writeAsBytesSync(pack('2026-12-23'));
    final data = build();
    await data.route([inHessen, inBayern]);
    expect(data.question, ['bayern']);
    expect(host.asked, isEmpty);
    await data.answer(true);
    await idle(data);
    expect(host.asked, ['index.json', 'bayern.roads']);
    expect(File('${folder.path}/bayern.roads').readAsBytesSync(), host.files['bayern.roads']);
    expect((await library.paths()).length, 3);
    // once there, never loaded again
    await data.route([inHessen, inBayern]);
    await build().route([inHessen, inBayern]);
    expect(host.asked.where((n) => n == 'bayern.roads'), hasLength(1));
  });

  test('the file in the app is no state: it may hold only a part of one', () async {
    final data = build();
    await data.route([inHessen, inBayern]);
    expect(data.question, ['hessen', 'bayern']);
    expect((await library.paths()).length, 1, reason: 'it is used all the same');
  });

  test('the whole country: loaded one after the other, goes on after a new start, deleted at once', () async {
    for (final id in ['hessen', 'sachsen']) {
      host.files['$id.roads'] = pack('2026-12-23');
    }
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    final first = build();
    await first.init();
    expect((first.missing.length, first.missingSize, first.wholeWanted), (3, 60, false));
    final seen = <double>[];
    first.addListener(() => seen.add(first.wholeProgress));
    unawaited(first.want(first.missing));
    await Future<void>.delayed(Duration.zero);
    expect(first.wholeWanted, isTrue);
    while (first.present.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    first.dispose(); // the app is closed
    made.remove(first);
    expect(seen.first, 0);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final second = build();
    await second.init();
    await idle(second);
    expect((second.missing.length, second.wholeProgress, second.present.length), (0, 1.0, 3));
    File('${folder.path}/bayern.0123.part').writeAsBytesSync([1]);
    await second.deleteAll();
    expect(folder.listSync(), isEmpty);
    expect((second.missing.length, second.wholeProgress), (3, 0.0));
    expect(File(shipped).existsSync(), isTrue);
  });

  /// Bavaria with 20 bytes of roads and 5 of land, as the app knows it.
  RoadData withLand() {
    final list = jsonDecode(states) as Map;
    (list['states'] as List)[1]['land'] = 5;
    final data = RoadData(base: base, library: library, network: network, list: () async => jsonEncode(list));
    made.add(data);
    return data;
  }

  test('a state comes with its land for the own map, and both are deleted together', () async {
    final land = '${tmp.path}/bayern.land';
    writeLand(land, const {});
    host.files['bayern.land'] = File(land).readAsBytesSync();
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    final data = withLand();
    await data.init();
    await data.want(['bayern']);
    await idle(data);
    expect(host.asked.where((n) => n != 'index.json'), ['bayern.roads', 'bayern.land']);
    expect(await library.lands(), ['${folder.path}/bayern.land']);
    expect(data.complete('bayern'), isTrue);
    await data.delete('bayern');
    expect(folder.listSync(), isEmpty);
  });

  test('a state loaded before there was an own map: only the land is loaded, by itself on a route', () async {
    final land = '${tmp.path}/bayern.land';
    writeLand(land, const {});
    host.files['bayern.land'] = File(land).readAsBytesSync();
    File('${folder.path}/bayern.roads').writeAsBytesSync(host.files['bayern.roads']!);
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    final data = withLand();
    await data.init();
    expect((data.complete('bayern'), data.missingOf(data.state('bayern')!)), (false, 5));
    await data.route([inBayern]);
    await idle(data);
    expect(host.asked.where((n) => n != 'index.json'), ['bayern.land']);
    expect(data.complete('bayern'), isTrue);
    await data.route([inBayern]);
    expect(host.asked.where((n) => n == 'bayern.land'), hasLength(1));
  });

  test('a file that is no land file is not taken', () async {
    host.files['bayern.land'] = [1, 2, 3];
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    final data = withLand();
    await data.init();
    await data.want(['bayern']);
    await idle(data);
    expect(await library.lands(), isEmpty);
    expect(data.present['bayern']!.land, isFalse, reason: 'the roads are of use all the same');
  });

  test('after a no nothing is requested and nothing asked again', () async {
    final data = build();
    await data.route([inBayern]);
    await data.answer(false);
    await data.route([inBayern]);
    expect([...data.question, ...host.asked], isEmpty);
  });

  test('goes on where a download broke off', () async {
    final whole = host.files['bayern.roads']!;
    final sum = sha256.convert(whole).toString().substring(0, 12);
    File('${folder.path}/bayern.$sum.part').writeAsBytesSync(whole.sublist(0, 100));
    SharedPreferences.setMockInitialValues({
      'roadData.consent': true,
      'roadData.wanted': ['bayern'],
    });
    final data = build();
    await data.init();
    await idle(data);
    expect(host.ranges, ['bytes=100-']);
    expect(File('${folder.path}/bayern.roads').readAsBytesSync(), whole);
    expect(folder.listSync(), hasLength(1));
  });

  test('a short break of the connection: goes on by itself within seconds, without a message', () async {
    host.breaks = 1;
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    final data = build();
    await data.init();
    final told = <RoadNews>[];
    data.addListener(() => told.addAll([?data.news?.news]));
    final watch = Stopwatch()..start();
    await data.want(['bayern']);
    while (data.present['bayern'] == null) {
      if (watch.elapsed > const Duration(seconds: 10)) fail('it does not go on');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(host.ranges.first, isNull);
    expect(host.ranges.last, startsWith('bytes='));
    expect(told, isNot(contains(RoadNews.interrupted)));
  });

  test('a file with a wrong checksum is not taken; the old one stays', () async {
    final old = pack('2026-11-01');
    File('${folder.path}/bayern.roads').writeAsBytesSync(old);
    host.wrongSum = 'bayern.roads';
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    network.free = true;
    final data = build();
    final told = <RoadNews>{};
    data.addListener(() => told.addAll([?data.news?.news]));
    await data.init();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await idle(data);
    expect(told, containsAll([RoadNews.corrupt, RoadNews.failed]));
    expect(File('${folder.path}/bayern.roads').readAsBytesSync(), old);
    expect(folder.listSync(), hasLength(1), reason: 'nothing of the bad file is left');
  });

  test('a new version: loaded at once when free, else suggested, and not again for a week', () async {
    File('${folder.path}/bayern.roads').writeAsBytesSync(pack('2026-11-01'));
    SharedPreferences.setMockInitialValues({'roadData.consent': true});
    final data = build();
    await data.init();
    await data.checkUpdates();
    expect(data.offer, ['bayern']);
    expect(host.asked, isNot(contains('bayern.roads')));
    await data.later();
    now = now.add(const Duration(days: 6));
    await data.checkUpdates();
    expect(data.offer, isEmpty);
    network.free = true;
    await data.checkUpdates();
    await idle(data);
    expect(data.present['bayern']!.date, '2026-12-23');
  });

  test("the driver's own limit goes before the loaded data, also after a new version", () async {
    File('${folder.path}/hessen.roads').writeAsBytesSync(pack('2026-12-10', limit: '100'));
    final route = RoutingService.parseOsrm(_east, TravelMode.car).first;
    Future<SpeedWatch> drive() async {
      // as after a new start of the app
      final watch = SpeedWatch(
        OverpassService(
          store: WayStore(pack: library.cells),
          client: MockClient((_) async => jsonResponse({'elements': []})),
          wait: (_) async {},
        ),
        storage: StorageService(),
        onChange: () {},
      );
      addTearDown(watch.dispose);
      watch.start(route);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      watch.update(at(0, 500), 90, 20);
      watch.update(at(0, 500), 90, 20);
      return watch;
    }

    final first = await drive();
    expect(first.shownLimit, 100);
    first.tapSign(60);
    expect(first.shownLimit, 60);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    File('${folder.path}/hessen.roads').writeAsBytesSync(pack('2026-12-23', limit: '120'));
    await library.refresh();
    final second = await drive();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(second.shownLimit, 60);
    second.release();
    expect(second.shownLimit, 120, reason: 'the new file is in use underneath');
  });

  test('two files as one: the newer goes first, a route crosses the border', () async {
    final west = '${tmp.path}/w.roads', east = '${tmp.path}/e.roads';
    const border = [(0, 0), (0, 3000)];
    // columns of cells: west of 9.015 and east of it
    writePack(
      west,
      const [TestWay(1, border, name: 'alt')],
      date: '2026-11-01',
      columns: (595, 600),
    );
    writePack(
      east,
      const [TestWay(1, border, name: 'neu')],
      date: '2026-12-01',
      columns: (600, 606),
    );
    final both = RoadPacks.open([west, east])!;
    addTearDown(both.close);
    expect(both.cell('5000_600')!.ways.single.name, 'neu');
    expect(both.cell('5000_599')!.ways, isNotNull);
    expect(OfflineRouter.calculate([west], [at(0, 0), at(0, 3000)], null, 60).outside, isTrue);
    final route = OfflineRouter.calculate([west, east], [at(0, 0), at(0, 3000)], null, 60).route!;
    expect(route.distance, closeTo(3000, 50));
  });
}
