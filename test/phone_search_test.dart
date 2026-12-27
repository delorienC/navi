import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/place_search.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/own_map/land_pack.dart';
import 'package:navi/services/phone_search/phone_search.dart';
import 'package:navi/services/phone_search/town_list.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_offline.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/land_writer.dart';
import 'support/pack_writer.dart';

void main() {
  late Directory tmp;
  late String land, roads;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('navi_search');
    land = '${tmp.path}/a.land';
    roads = '${tmp.path}/a.roads';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  void towns(List<(PlaceKind, String, num, num)> list) {
    final tiles = <(int, int, int), (List<TestShape>, List<TestPlace>)>{};
    for (final (kind, name, n, e) in list) {
      final p = at(n, e), s = math.sin(p.latitude * math.pi / 180);
      final x = (p.longitude + 180) / 360 * 4096, y = (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * 4096;
      (tiles[(12, x.floor(), y.floor())] ??= (
        const [],
        [],
      )).$2.add((kind, name, ((x % 1) * 4096).floor(), ((y % 1) * 4096).floor()));
    }
    writeLand(land, tiles);
  }

  TestWay street(int id, String name, num n, num e, {num long = 200, String kind = 'residential'}) =>
      TestWay(id, [(n, e), (n + long / 2, e), (n + long, e)], tags: {'highway': kind}, name: name);

  PhoneHits find(String query, {LatLng? near}) =>
      PhoneSearch(TownList.of([land]), [roads]).find(query, near ?? at(0, 0));
  List<(String, String?, String?)> names(String query, {LatLng? near}) => [
    for (final h in find(query, near: near).hits) (h.name, h.town, h.part),
  ];

  void country() {
    towns([
      (PlaceKind.town, 'Altenau am Fluss', 0, 0),
      (PlaceKind.suburb, 'Nordend', 1500, 0),
      (PlaceKind.village, 'Kleindorf', -4000, 0),
      (PlaceKind.village, 'Neustadt', -4500, 3500),
      (PlaceKind.hamlet, 'Neustadt', 4500, -3500),
    ]);
    writePack(roads, [
      street(1, 'Hauptstraße', 100, 100),
      street(2, 'Hauptstraße', 300, 100), // goes on
      street(3, 'Hauptstraße', -4000, 200),
      street(4, 'Lindenweg', 1500, 100),
      street(5, 'Straße des 17. Juni', 0, 300),
      street(6, 'Altenauer Straße', -4000, -300),
      street(7, 'Bahnhofstraße', 200, -300),
    ]);
  }

  test('a street in a town, in any order, with house number and postcode', () {
    country();
    for (final q in [
      'Hauptstraße 5 Altenau',
      'altenau hauptstr.',
      '99999 Altenau am Fluss, Hauptstr. 12 a',
      'Altenau Haupt',
    ]) {
      final r = find(q);
      expect((r.hits.first.name, r.hits.first.town), ('Hauptstraße', 'Altenau am Fluss'), reason: q);
      expect(r.house, q.contains(RegExp(r' \d{1,2}\b')), reason: q);
      expect(distanceMeters(r.hits.first.at, at(300, 100)), lessThan(120), reason: 'the middle of both pieces');
    }
    expect(names('Kleindorf Hauptstraße').first, ('Hauptstraße', 'Kleindorf', null));
    expect(
      names('Altenau Hauptstraße').where((h) => h.$2 == 'Altenau am Fluss'),
      hasLength(1),
      reason: 'pieces of one street',
    );
    expect(find('Hauptstraße Altenau').hits.map((h) => (h.town, h.beside)), [
      ('Altenau am Fluss', null),
      ('Kleindorf', 'Altenau am Fluss'),
    ], reason: 'the one beside it says so');
    expect(names('Lindenweg Altenau').first, ('Lindenweg', 'Altenau am Fluss', 'Nordend'));
  });

  test('without a town: nearby, the same name first', () {
    country();
    expect(names('Hauptstraße', near: at(-3900, 0)).map((h) => h.$2), ['Kleindorf', 'Altenau am Fluss']);
    expect(names('Straße des 17. Juni').single.$1, 'Straße des 17. Juni');
    expect(find('Straße des 17. Juni').hits, hasLength(1));
    expect(names('Altenau').first, ('Altenau am Fluss', null, null), reason: 'the town before Altenauer Straße');
    expect(names('Altenauer Straße').single.$1, 'Altenauer Straße');
  });

  test('towns: also while typing, twins are told apart', () {
    country();
    expect(names('kleind'), [('Kleindorf', null, null)]);
    expect(names('Neustadt').map((h) => h.$2), ['Altenau am Fluss', 'Altenau am Fluss']);
    expect(find('Neustadt').hits.map((h) => h.kind).toSet(), {PlaceKind.village, PlaceKind.hamlet});
    expect(find('Kleindorf 7').house, isFalse, reason: 'no street, no hint about houses');
  });

  test('a street that is not there: the town; nothing at all: nothing', () {
    country();
    expect(names('Kleindorf Rosengasse'), [('Kleindorf', null, null)]);
    expect(names('Rosengasse'), isEmpty);
    expect(names('  '), isEmpty);
    expect(
      PhoneSearch(TownList.of([land]), const []).find('Kleindorf', null).hits,
      hasLength(1),
      reason: 'no road file',
    );
  });

  test('the list of towns is kept beside the map and made anew for a new map', () {
    towns([(PlaceKind.town, 'Altenau', 0, 0)]);
    expect(TownList.of([land]).single.name, 'Altenau');
    final kept = File('$land${TownList.ending}');
    kept.writeAsStringSync(kept.readAsStringSync().replaceFirst('Altenau', 'Vom Zettel'));
    expect(TownList.of([land]).single.name, 'Vom Zettel');
    towns([(PlaceKind.town, 'Neuer Ort', 0, 0), (PlaceKind.town, 'Zweiter', 900, 0)]);
    expect([
      for (final t in TownList.of([land])) t.name,
    ], unorderedEquals(['Neuer Ort', 'Zweiter']));
    kept.writeAsStringSync(kept.readAsStringSync().split('\n').take(2).join('\n'));
    expect(TownList.of([land]), hasLength(2), reason: 'cut off');
    final whole = kept.readAsStringSync().split('\n');
    kept.writeAsStringSync([whole.first, 'damaged', ...whole.skip(2)].join('\n'));
    expect(TownList.of([land]), hasLength(2), reason: 'a damaged line');
    expect(kept.readAsStringSync().split('\n'), whole, reason: 'written anew');
    expect(TownList.of(['${tmp.path}/none']), isEmpty);
  });

  group('the search field', () {
    const home = Place(name: 'Marktweg 1', subtitle: 'Altenau', location: LatLng(50, 9));
    PhoneHit hit(String name, {PlaceKind? kind, String? town, String? part, String? beside, double lat = 50}) =>
        (name: name, at: LatLng(lat, 9), kind: kind, town: town, part: part, beside: beside);
    PlaceSearch field(PhoneHits hits, {http.Client? client}) {
      SharedPreferences.setMockInitialValues({});
      return PlaceSearch(
        GeocodingService(client: client ?? MockClient((_) async => throw const SocketException('none'))),
        StorageService(),
        () => null,
        onPhone: (_, _) async => hits,
        prepare: () async {},
      );
    }

    test('saved places first, then those of the phone, with sign and subtitle', () async {
      final s = field((
        hits: [
          hit('Marktdorf', kind: PlaceKind.village),
          hit('Marktdorf', kind: PlaceKind.suburb, town: 'Altenau', lat: 51),
          hit('Marktstraße', town: 'Altenau', part: 'Nordend'),
          hit('Marktstraße', town: 'Kleindorf', beside: 'Altenau'),
        ],
        house: true,
        noData: false,
      ))..home = home;
      await s.run('Markt');
      expect(
        [for (final p in s.results) (p.name, p.subtitle, p.sign)],
        [
          ('Marktweg 1', 'Altenau', PlaceSign.home),
          ('Marktdorf', 'Dorf', PlaceSign.town),
          ('Marktdorf', 'Ortsteil bei Altenau', PlaceSign.town),
          ('Marktstraße', 'Straße in Nordend, Altenau', PlaceSign.street),
          ('Marktstraße', 'Straße in Kleindorf bei Altenau', PlaceSign.street),
        ],
      );
      expect(s.noHouses, isTrue);
      expect(s.submit('Markt')?.name, 'Marktweg 1');
    });

    test('Enter with several of one name leaves the choice to the driver', () async {
      final s = field((hits: [hit('Neustadt'), hit('Neustadt', lat: 51)], house: false, noData: false));
      await s.run('Neustadt');
      expect(s.submit('Neustadt'), isNull);
      expect(s.results, hasLength(2), reason: 'the list stays');
    });

    test('no state on the phone', () async {
      final s = field((hits: const [], house: false, noData: true));
      await s.run('Neustadt');
      expect(s.noState, isTrue);
      expect(s.error, OfflineTexts.searchNoState);
    });

    testWidgets('a network that does not answer: after four seconds the phone', (tester) async {
      final answer = Completer<http.Response>();
      final s = field((hits: [hit('Neustadt')], house: false, noData: false), client: MockClient((_) => answer.future));
      final done = s.run('Neustadt');
      await tester.pump(const Duration(seconds: 3));
      expect(s.results, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      await done;
      expect(s.results.single.name, 'Neustadt');
      answer.complete(http.Response('{"features":[]}', 200));
      await tester.pump(const Duration(seconds: 1));
      expect(s.results, hasLength(1), reason: 'the list does not change under the finger');
    });
  });
}
