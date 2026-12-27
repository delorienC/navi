import 'dart:ui' show Brightness;

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/models.dart';

void main() {
  group('automatic zoom', () {
    double car(double kmh, [MapZoom z = MapZoom.normal]) => navZoom(mode: TravelMode.car, kmh: kmh, choice: z);

    test('the faster, the farther away, without steps', () {
      expect(car(20), 17.5);
      expect(car(30), 17.5);
      expect(car(80), closeTo(16.0, 0.01));
      expect(car(130), 14.5);
      expect(car(200), 14.5);
      expect(car(55), lessThan(car(50)));
      expect(car(51), lessThan(car(50)));
    });

    test('near and far shift every speed by one step', () {
      expect(car(80, MapZoom.near), closeTo(17.0, 0.01));
      expect(car(80, MapZoom.far), closeTo(15.0, 0.01));
    });

    test('on foot and by bike the zoom stays close', () {
      expect(navZoom(mode: TravelMode.foot, kmh: 5, choice: MapZoom.normal), 18);
      expect(navZoom(mode: TravelMode.bike, kmh: 20, choice: MapZoom.far), 16.5);
    });
  });

  test('the zoom glides: one update moves it a little, not at once', () {
    expect(glideZoom(current: 17.5, target: 15.0), closeTo(17.35, 0.001));
    expect(glideZoom(current: 15.0, target: 17.5), closeTo(15.15, 0.001));
    expect(glideZoom(current: 16.0, target: 16.05), 16.05);
  });

  test('the map turns with the driving direction or keeps north up', () {
    expect(mapBearing(MapOrientation.heading, 90), 90);
    expect(mapBearing(MapOrientation.north, 90), 0);
    expect(mapBearing(MapOrientation.heading, null), 0);
  });

  test('on the route the map follows the road, off the route the GPS heading', () {
    // A wrong GPS heading of 0 (some phones and the emulator send it) must
    // not turn the map north while the road leads north-east.
    expect(driveBearing(heading: 0, routeBearing: 60, onRoute: true), 60);
    expect(driveBearing(heading: 10, routeBearing: 60, onRoute: false), 10);
    expect(driveBearing(heading: null, routeBearing: null, onRoute: false), isNull);
  });

  test('each style has its own colour filter, the normal map has none', () {
    expect(mapStyleMatrix(MapStyle.pale), isNotNull);
    expect(mapStyleMatrix(MapStyle.normal), isNull);
  });

  test('settings survive as names and fall back to the default', () {
    final s = MapViewSettings.decode(
      const MapViewSettings(
        zoom: MapZoom.far,
        orientation: MapOrientation.north,
        style: MapStyle.normal,
        night: NightMap.never,
      ).encode(),
    );
    expect(s.zoom, MapZoom.far);
    expect(s.orientation, MapOrientation.north);
    expect(s.style, MapStyle.normal);
    expect(s.night, NightMap.never);
    final broken = MapViewSettings.decode('kaputt');
    expect(broken.zoom, MapZoom.normal);
    expect(broken.orientation, MapOrientation.heading);
    expect(broken.style, MapStyle.pale);
    expect(broken.night, NightMap.automatic);
  });

  test('who had chosen the old night style gets it by itself, over the pale map', () {
    final s = MapViewSettings.decode('{"zoom":"far","style":"night"}');
    expect((s.zoom, s.style, s.night), (MapZoom.far, MapStyle.pale, NightMap.automatic));
  });

  group('appearance', () {
    test('is saved and read again', () {
      for (final a in Appearance.values) {
        expect(MapViewSettings.decode(MapViewSettings(appearance: a).encode()).appearance, a);
      }
    });

    test('settings saved before it existed, and broken ones, follow the phone', () {
      expect(MapViewSettings.decode('{"zoom":"far","style":"night"}').appearance, Appearance.system);
      expect(MapViewSettings.decode('{"appearance":"purple"}').appearance, Appearance.system);
      expect(MapViewSettings.decode(null).appearance, Appearance.system);
      expect(MapViewSettings.decode('{"zoom":"far"}').zoom, MapZoom.far);
    });

    test('changing another setting keeps it', () {
      final s = const MapViewSettings(appearance: Appearance.dark).copyWith(zoom: MapZoom.near);
      expect(s.appearance, Appearance.dark);
    });

    test('light and dark win over the phone, system follows it', () {
      for (final phone in Brightness.values) {
        expect(isDarkAppearance(Appearance.light, phone), isFalse);
        expect(isDarkAppearance(Appearance.dark, phone), isTrue);
      }
      expect(isDarkAppearance(Appearance.system, Brightness.dark), isTrue);
      expect(isDarkAppearance(Appearance.system, Brightness.light), isFalse);
      expect(isDarkAppearance(Appearance.system, Brightness.light, darkMap: true), isTrue);
      expect(isDarkAppearance(Appearance.light, Brightness.light, darkMap: true), isFalse);
    });
  });
}
