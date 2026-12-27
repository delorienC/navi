import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/bounded_client.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/osm_notes_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/own_map/land_pack.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/phone_search/town_list.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/road_data/state_download.dart';
import 'package:navi/services/road_pack.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/traffic_models.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/land_writer.dart';

/// [body] as JSON, padded with blanks until it is larger than any answer may be.
http.Response _huge(Object body) {
  final text = utf8.encode(jsonEncode(body));
  final bytes = Uint8List(maxResponseBytes + 1)..fillRange(0, maxResponseBytes + 1, 32);
  bytes.setAll(0, text);
  return http.Response.bytes(bytes, 200, headers: {'content-type': 'application/json'});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    tmp = Directory.systemTemp.createTempSync('navi_small');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a server that answers 400 because there is no route says so', () async {
    final service = RoutingService(client: MockClient((_) async => jsonResponse({'code': 'NoRoute'}, 400)));
    await expectLater(
      service.route(const LatLng(50, 9), const LatLng(51, 9)),
      throwsA(
        isA<RoutingException>()
            .having((e) => e.message, 'message', 'Keine Route gefunden')
            .having((e) => e.down, 'down', isFalse),
      ),
    );
  });

  test('another 400 is still reported with its number', () async {
    final service = RoutingService(client: MockClient((_) async => http.Response('nonsense', 400)));
    await expectLater(
      service.route(const LatLng(50, 9), const LatLng(51, 9)),
      throwsA(isA<RoutingException>().having((e) => e.message, 'message', contains('400'))),
    );
  });

  test('an empty list of towns beside a map is made anew', () {
    final land = '${tmp.path}/a.land';
    writeLand(land, {
      (12, 2150, 1390): (const [], const [(PlaceKind.town, 'Altenau', 100, 100)]),
    });
    File('$land${TownList.ending}').writeAsStringSync('');
    expect(
      [
        for (final t in TownList.of([land])) t.name,
      ],
      ['Altenau'],
    );
  });

  test('a road file whose list of cells is cut off is not opened', () {
    final path = '${tmp.path}/a.roads';
    List<int> u32(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
    final head = zlib.encode(utf8.encode(jsonEncode({'date': '2026-12-22', 'tags': [], 'names': []})));
    // Two cells are announced, one and a half are there.
    File(path).writeAsBytesSync([...'NAVIRD02'.codeUnits, ...u32(head.length), ...head, ...u32(2), ...Uint8List(24)]);
    expect(RoadPack.open(path), isNull);
    // Nonsense as the number of cells must not reserve gigabytes.
    File(path).writeAsBytesSync([...'NAVIRD02'.codeUnits, ...u32(head.length), ...head, ...u32(0xfffffff)]);
    expect(RoadPack.open(path), isNull);
  });

  test('a change of the saved stretches that fails does not stop the later ones', () async {
    final storage = StorageService();
    final trail = OwnTrail(
      sign: 30,
      kmh: 30,
      roadClass: RoadClass.values.first,
      from: const LatLng(50, 9),
      to: const LatLng(50.01, 9),
      startedAt: DateTime(2026, 12, 27, 9),
      endedAt: DateTime(2026, 12, 27, 9, 5),
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('own_trails', 1); // unreadable: the change fails
    await expectLater(storage.addOwnTrail(trail), throwsA(anything));
    await prefs.remove('own_trails');
    await storage.addOwnTrail(trail);
    expect(await storage.ownTrails(), hasLength(1));
  });

  test('ending the app ends the search that is still waiting to be sent', () async {
    var asked = 0;
    final controller = NaviController(
      location: TestLocation(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      geocoder: GeocodingService(
        client: MockClient((_) async {
          asked++;
          return jsonResponse({'features': []});
        }),
      ),
    );
    controller.search.onChanged('Altenau');
    controller.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    expect(asked, 0);
  });

  group('an answer too large to be real is broken off', () {
    test('by the client, also when it arrives in pieces', () async {
      var sent = 0;
      final client = BoundedClient(
        MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.fromIterable(List.generate(10, (_) => Uint8List(10))).map((c) {
              sent += c.length;
              return c;
            }),
            200,
          ),
        ),
        limit: 25,
      );
      await expectLater(client.get(Uri.parse('https://example.org')), throwsA(isA<ResponseTooLarge>()));
      expect(sent, lessThan(100), reason: 'the rest is not read');
    });

    test('an answer up to the limit arrives whole', () async {
      final client = BoundedClient(MockClient((_) async => http.Response('12345', 201)), limit: 5);
      final res = await client.get(Uri.parse('https://example.org'));
      expect((res.body, res.statusCode), ('12345', 201));
    });

    test('routes', () async {
      final service = RoutingService(client: MockClient((_) async => _huge(osrmNorth())));
      await expectLater(
        service.route(const LatLng(50, 10), const LatLng(50.018, 10)),
        throwsA(isA<RoutingException>()),
      );
    });

    test('search', () async {
      final service = GeocodingService(client: MockClient((_) async => _huge({'features': []})));
      await expectLater(service.search('Altenau'), throwsA(anything));
    });

    test('roads around the car', () async {
      final service = OverpassService(client: MockClient((_) async => _huge({'elements': []})), wait: (_) async {});
      await expectLater(service.post('q', check: (_) {}), throwsA(isA<OverpassException>()));
    });

    test('traffic', () async {
      final service = TrafficService(
        client: MockClient((_) async => _huge({for (final f in TrafficFeed.values) f.name: []})),
      );
      final report = await service.reportFor(RoutingService.parseOsrm(osrmNorth(ref: 'A 5'), TravelMode.car).first);
      expect(report.failedRoads, ['A5']);
    });

    test('a sent note', () async {
      final service = OsmNotesService(client: MockClient((_) async => _huge({'id': 1})));
      expect((await service.send(50, 9, 'x')).ok, isFalse);
    });

    test('the list of the road files', () async {
      final client = MockClient((_) async => _huge({'states': []}));
      await expectLater(fetchIndex(client, 'http://base', 'test'), throwsA(isA<ResponseTooLarge>()));
    });

    test('but never a road file, which is larger than that', () async {
      const size = maxResponseBytes + 1024;
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(Stream.fromIterable([Uint8List(maxResponseBytes), Uint8List(1024)]), 200),
      );
      var arrived = 0;
      // All of it arrives and reaches the check of the content.
      await expectLater(
        downloadFile(
          client,
          Uri.parse('http://base/a.roads'),
          (name: 'a.roads', size: size, sha256: '0' * 64),
          tmp,
          'test',
          onProgress: (bytes) => arrived = bytes,
        ),
        throwsA(isA<CorruptDownload>()),
      );
      expect(arrived, size);
    });
  });
}
