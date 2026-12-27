import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/place_search.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/own_map/land_pack.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/town_middle.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/land_writer.dart';

void main() {
  late List<Uri> asked;
  GeocodingService serviceWithPhotonDown() => GeocodingService(
    client: MockClient((request) async {
      asked.add(request.url);
      if (request.url.host.contains('photon')) return http.Response('', 503);
      return http.Response(
        '[{"name":"Brandenburger Tor","display_name":"Brandenburger Tor, Berlin","lat":"52.5163","lon":"13.3777"}]',
        200,
      );
    }),
  );
  setUp(() => asked = []);

  test('suggestions while typing never go to Nominatim', () async {
    await expectLater(serviceWithPhotonDown().search('Brandenburger Tor'), throwsException);
    expect(asked.map((u) => u.host), ['photon.komoot.io']);
  });

  test('a submitted search falls back to Nominatim', () async {
    final places = await serviceWithPhotonDown().search('Brandenburger Tor', submitted: true);
    expect(places.single.name, 'Brandenburger Tor');
    expect(asked.last.host, 'nominatim.openstreetmap.org');
  });

  test('the search only learns the rough location', () async {
    await serviceWithPhotonDown().search('Brandenburger Tor', near: const LatLng(52.51631, 13.37777), submitted: true);
    expect(asked.first.queryParameters, containsPair('lat', '52.52'));
    expect(asked.first.queryParameters, containsPair('lon', '13.38'));
    expect(asked.last.queryParameters['viewbox'], '12.38,53.52,14.38,51.52');
  });

  group('a municipality is the town it is named after, not its middle in the woods', () {
    Map<String, dynamic> hit(String name, String value, double lat, double lon) => {
      'geometry': {
        'coordinates': [lon, lat],
      },
      'properties': {
        'name': name,
        'osm_key': 'place',
        'osm_value': value,
        'country': 'Deutschland',
        'extent': [lon - 0.06, lat + 0.06, lon + 0.06, lat - 0.06],
      },
    };
    Future<List<LatLng>> ask(List<Map<String, dynamic>> hits, {LatLng? onPhone}) async {
      final service = GeocodingService(
        client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode({'features': hits})), 200)),
        town: (name, area) async => onPhone,
      );
      return [for (final p in await service.search('Neustadt')) p.location];
    }

    final wood = hit('Neustadt am Fluss', 'municipality', 50.03, 7.89);

    test('the town is another hit', () async {
      final found = await ask([wood, hit('Neustadt', 'town', 60, 9), hit('Neustadt', 'town', 49.98, 7.92)]);
      expect(found.first, const LatLng(49.98, 7.92));
    });

    test('the town is on the maps of the phone, or nowhere', () async {
      expect((await ask([wood], onPhone: const LatLng(49.98, 7.92))).single, const LatLng(49.98, 7.92));
      expect((await ask([wood])).single, const LatLng(50.03, 7.89));
      expect(
        (await ask([hit('Neustadt', 'town', 50.03, 7.89)], onPhone: const LatLng(1, 1))).single,
        const LatLng(50.03, 7.89),
        reason: 'a town is where it is',
      );
    });

    test('also from Nominatim', () async {
      final service = GeocodingService(
        client: MockClient(
          (r) async => r.url.host.contains('photon')
              ? http.Response('', 503)
              : http.Response(
                  '[{"name":"Neustadt","display_name":"Neustadt, Hessen","lat":"50.03","lon":"7.89",'
                  '"addresstype":"municipality","boundingbox":["49.97","50.08","7.83","7.94"]}]',
                  200,
                ),
        ),
        town: (name, area) async => inArea(const LatLng(49.98, 7.92), area) ? const LatLng(49.98, 7.92) : null,
      );
      expect((await service.search('Neustadt', submitted: true)).single.location, const LatLng(49.98, 7.92));
    });

    test('towns saved earlier are put right once, streets stay', () async {
      const wrong = Place(name: 'Neustadt am Fluss', subtitle: '65385, Deutschland', location: LatLng(50.03, 7.89));
      const street = Place(
        name: 'Hauptstraße 1',
        subtitle: '65385 Neustadt, Deutschland',
        location: LatLng(50.03, 7.89),
      );
      const near = Place(name: 'Altstadt', subtitle: 'Deutschland', location: LatLng(49.981, 7.921));
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();
      await storage.setRecent([wrong, street, near]);
      final s = PlaceSearch(
        GeocodingService(client: MockClient((_) async => http.Response('', 503))),
        storage,
        () => null,
        mend: (places) => mendTowns(places, town: (_, _) async => const LatLng(49.98, 7.92)),
      );
      await s.loadSaved();
      expect([for (final p in s.recent) p.location], [const LatLng(49.98, 7.92), street.location, near.location]);
      expect(await storage.recent(), s.recent);
    });

    test('found in a map file', () {
      final tmp = Directory.systemTemp.createTempSync('navi_town');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final path = '${tmp.path}/a.land';
      // Tile 2138/1389 of zoom 12: about 7.91 to 8.00 east, 49.95 to 50.01 north.
      writeLand(path, {
        (12, 2138, 1389): (
          const [],
          const [
            (PlaceKind.village, 'Altneustadt', 100, 100),
            (PlaceKind.suburb, 'Neustadt am Fluss', 200, 200),
            (PlaceKind.town, 'Neustadt', 2048, 2048),
          ],
        ),
      });
      const area = (south: 49.95, west: 7.85, north: 50.10, east: 8.05);
      final town = townIn([path], 'Neustadt am Fluss', area)!;
      expect(town.longitude, closeTo((2138.5 / 4096) * 360 - 180, 1e-6));
      expect(inArea(town, area), isTrue);
      expect(townIn([path], 'Neuburg', area), isNull);
      expect(townIn([path], 'Neustadt', (south: 49.95, west: 7.85, north: 50.10, east: 7.86)), isNull);
    });
  });
}
