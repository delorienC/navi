import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/format.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/instructions.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';

/// Synthetische OSRM-Antwort: 1 km nach Norden, dann rechts 500 m nach Osten.
Map<String, dynamic> sampleOsrm() {
  const a = [10.0, 50.0];
  const b = [10.0, 50.009]; // ~1000 m nördlich
  const c = [10.007, 50.009]; // about 500 m to the east
  return {
    'code': 'Ok',
    'routes': [
      {
        'distance': 1500.0,
        'duration': 120.0,
        'geometry': {
          'coordinates': [
            a,
            [10.0, 50.0045],
            b,
            [10.0035, 50.009],
            c,
          ],
        },
        'legs': [
          {
            'steps': [
              {
                'distance': 1000.0,
                'duration': 80.0,
                'name': 'Hauptstraße',
                'maneuver': {'type': 'depart', 'location': a},
              },
              {
                'distance': 500.0,
                'duration': 40.0,
                'name': 'Bahnhofstraße',
                'maneuver': {'type': 'turn', 'modifier': 'right', 'location': b},
              },
              {
                'distance': 0.0,
                'duration': 0.0,
                'name': 'Bahnhofstraße',
                'maneuver': {'type': 'arrive', 'location': c},
              },
            ],
          },
        ],
      },
    ],
  };
}

void main() {
  group('Geometrie', () {
    test('Distanz 1 Breitengrad ~ 111 km', () {
      final d = distanceMeters(const LatLng(50, 10), const LatLng(51, 10));
      expect(d, closeTo(111195, 300));
    });

    test('Kurs nach Osten ist 90°', () {
      expect(bearingDegrees(const LatLng(50, 10), const LatLng(50, 10.01)), closeTo(90, 0.5));
    });

    test('Projektion auf Linie', () {
      final pts = [const LatLng(50, 10), const LatLng(50.009, 10)];
      final cum = cumulativeDistances(pts);
      final p = projectOnLine(const LatLng(50.0045, 10.0003), pts, cum);
      expect(p.along, closeTo(500, 5));
      expect(p.offset, closeTo(21.5, 2));
    });
  });

  group('Formatierung', () {
    test('Distanzen', () {
      expect(formatDistance(42), '40 m');
      expect(formatDistance(430), '450 m');
      expect(formatDistance(1530), '1,5 km');
      expect(formatDistance(23400), '23 km');
    });
    test('Sprachdistanzen', () {
      expect(spokenDistance(300), '300 Metern');
      expect(spokenDistance(1000), 'einem Kilometer');
      expect(spokenDistance(1600), '1,5 Kilometern');
      expect(spokenDistance(2100), '2 Kilometern');
    });
    test('Dauer', () {
      expect(formatDuration(20), '< 1 Min.');
      expect(formatDuration(600), '10 Min.');
      expect(formatDuration(3900), '1 Std. 5 Min.');
    });
  });

  group('Anweisungen', () {
    RouteStep step(String type, {String? mod, int? exit, String name = 'Ringstraße'}) => RouteStep(
      maneuver: Maneuver(type: type, modifier: mod, exit: exit, location: const LatLng(0, 0)),
      name: name,
      distance: 0,
      duration: 0,
    );

    test('Abbiegen', () {
      expect(instructionFor(step('turn', mod: 'right')), 'Rechts abbiegen auf Ringstraße');
      expect(instructionFor(step('turn', mod: 'slight left', name: '')), 'Leicht links abbiegen');
    });
    test('Kreisverkehr', () {
      expect(instructionFor(step('roundabout', exit: 2)), 'Im Kreisverkehr die zweite Ausfahrt nehmen auf Ringstraße');
    });
    test('Ankunft', () {
      expect(instructionFor(step('arrive', mod: 'left')), 'Ziel erreicht, es befindet sich links');
    });
    test('Start zu Fuß', () {
      expect(instructionFor(step('depart'), mode: TravelMode.foot), 'Gehen Sie los auf Ringstraße');
    });
  });

  group('OSRM-Auswertung', () {
    test('liest Route und Manöverpositionen', () {
      final routes = RoutingService.parseOsrm(sampleOsrm(), TravelMode.car);
      expect(routes, hasLength(1));
      final r = routes.first;
      expect(r.points, hasLength(5));
      expect(r.steps, hasLength(3));
      expect(r.steps[1].alongRoute, closeTo(1000, 10));
      expect(r.steps[2].alongRoute, closeTo(r.lineLength, 1));
    });

    test('NoRoute wird gemeldet', () {
      expect(() => RoutingService.parseOsrm({'code': 'NoRoute'}, TravelMode.car), throwsA(isA<RoutingException>()));
    });
  });

  group('Photon-Auswertung', () {
    test('baut Name und Adresse', () {
      final places = GeocodingService.parsePhoton({
        'features': [
          {
            'geometry': {
              'coordinates': [13.4, 52.5],
            },
            'properties': {
              'name': 'Brandenburger Tor',
              'street': 'Pariser Platz',
              'postcode': '10117',
              'city': 'Berlin',
              'country': 'Deutschland',
            },
          },
          {
            'geometry': {
              'coordinates': [11.5, 48.1],
            },
            'properties': {'street': 'Marienplatz', 'housenumber': '8', 'postcode': '80331', 'city': 'München'},
          },
        ],
      });
      expect(places[0].name, 'Brandenburger Tor');
      expect(places[0].subtitle, 'Pariser Platz, 10117 Berlin, Deutschland');
      expect(places[1].name, 'Marienplatz 8');
      expect(places[1].location.latitude, 48.1);
    });
  });

  group('Navigation', () {
    test('Ansagen, nächstes Manöver und Ankunft beim Abfahren der Route', () {
      final r = RoutingService.parseOsrm(sampleOsrm(), TravelMode.car).first;
      final said = <String>[];
      final engine = NavigationEngine(r, onAnnounce: said.add);

      NavState? st;
      for (var m = 0.0; m <= r.lineLength; m += 10) {
        st = engine.update(pointAlong(r.points, r.cumulative, m), accuracy: 5, speed: 0);
        if (m == 500) {
          expect(st.nextStep!.maneuver.type, 'turn');
          expect(st.distanceToNext, closeTo(500, 15));
          expect(st.remainingDistance, closeTo(r.lineLength - 500, 15));
        }
        if (m == 1200) expect(st.nextStep!.maneuver.type, 'arrive');
      }
      expect(st!.arrived, isTrue);
      printOnFailure(said.join(' | '));
      expect(said.first, startsWith('Fahren Sie los auf Hauptstraße. Dann nach'));
      expect(said, contains(matches(RegExp(r'^In \d+ Metern rechts abbiegen auf Bahnhofstraße$'))));
      expect(said, contains('Rechts abbiegen auf Bahnhofstraße'));
      expect(said.last, 'Du hast dein Ziel erreicht');
      expect(said, contains('In 400 Metern erreichen Sie Ihr Ziel'));
      // Each announcement only once.
      expect(said.toSet().length, said.length);
    });

    test('Abweichung von der Route wird nach 3 Positionen erkannt', () {
      final r = RoutingService.parseOsrm(sampleOsrm(), TravelMode.car).first;
      final engine = NavigationEngine(r);
      engine.update(pointAlong(r.points, r.cumulative, 300), accuracy: 5);
      const off = LatLng(50.0027, 10.003); // about 215 m east of the route
      engine.update(off, accuracy: 5);
      engine.update(off, accuracy: 5);
      expect(engine.needsReroute, isFalse);
      final st = engine.update(off, accuracy: 5);
      expect(st.offRoute, isTrue);
      expect(engine.needsReroute, isTrue);
    });
  });
}
