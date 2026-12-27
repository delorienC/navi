import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/place_search.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/saved_places.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/phone_search/phone_search.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_offline.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _home = Place(name: 'Lindenhofstraße 12', subtitle: '60999 Frankfurt am Main', location: LatLng(50.15, 8.7));
const _work = Place(name: 'Muster Landstraße 10', subtitle: '60998 Frankfurt', location: LatLng(50.11, 8.66));
const _cafe = Place(name: 'Café Größe', subtitle: 'Feldbergstr. 2, Königstein', location: LatLng(50.18, 8.46));

void main() {
  group('saved places are found tolerantly', () {
    List<String> find(String q) =>
        SavedPlaces.search(q, home: _home, work: _work, recent: const [_cafe]).map((p) => p.name).toList();

    test('"str." and "straße" are the same', () {
      expect(find('Lindenhofstr. 12'), ['Lindenhofstraße 12']);
      expect(find('lindenhof strasse'), ['Lindenhofstraße 12']);
      expect(find('Feldbergstraße'), ['Café Größe']);
      expect(find('muster landstr'), ['Muster Landstraße 10']);
    });

    test('case, umlauts and ß do not matter', () {
      expect(find('CAFE GROSSE'), ['Café Größe']);
      expect(find('Café Größe'), ['Café Größe']);
    });

    test('home and work are found by their names, every word must fit', () {
      expect(find('zuhause'), ['Lindenhofstraße 12']);
      expect(find('Arbeit'), ['Muster Landstraße 10']);
      expect(find('lindenhofstr 888'), isEmpty);
      expect(find(''), isEmpty);
    });
  });

  group('the search field without network', () {
    PlaceSearch search(Object failure) {
      SharedPreferences.setMockInitialValues({});
      return PlaceSearch(
        GeocodingService(client: MockClient((_) async => throw failure)),
        StorageService(),
        () => null,
        onPhone: (_, _) async => (hits: const <PhoneHit>[], house: false, noData: false),
      );
    }

    test('shows the saved places that fit, with the note', () async {
      final s = search(const SocketException('no network'));
      s.home = _home;
      s.recent = [_cafe];
      await s.run('lindenhofstr');
      expect(s.offline, isTrue);
      expect(s.results, [_home]);
      expect(s.error, OfflineTexts.searchOfflineNote);
    });

    test('says so when nothing saved fits', () async {
      final s = search(const SocketException('no network'));
      await s.run('Hamburg Hafen');
      expect(s.results, isEmpty);
      expect(s.error, OfflineTexts.searchOfflineEmpty);
    });

    test('a server that answers badly is not "offline"', () async {
      SharedPreferences.setMockInitialValues({});
      final s = PlaceSearch(
        GeocodingService(client: MockClient((_) async => http.Response('', 503))),
        StorageService(),
        () => null,
      );
      s.home = _home;
      await s.run('lindenhof');
      expect(s.offline, isFalse);
      expect(s.results, isEmpty);
    });
  });

  test('no spoken text of the dead-zone and reroute messages is a voice command', () {
    for (final t in [
      OfflineTexts.noNetNewDestinationSpoken,
      OfflineTexts.routeArrivedSpoken,
      OfflineTexts.reroutingSpoken,
      OfflineTexts.reroutedSpoken,
    ]) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
  });
}
