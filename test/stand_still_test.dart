import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:navi/logic/gps_tracker.dart';
import 'package:navi/logic/stand_still.dart';
import 'package:navi/services/location_service.dart';

import 'support/fakes.dart';

class _Settings extends GeolocatorPlatform {
  final filters = <int>[];
  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    filters.add(locationSettings!.distanceFilter);
    return const Stream.empty();
  }
}

void main() {
  /// One fix a second: the speeds in km/h and the metres really covered.
  List<int> shown(List<(double kmh, double metres)> fixes) {
    final s = StandStill();
    var north = 0.0, at = DateTime(2026, 12, 30);
    return [
      for (final (kmh, metres) in fixes)
        (s
                    .check(
                      Position(
                        latitude: 50 + (north += metres) / 111195,
                        longitude: 10,
                        timestamp: at = at.add(const Duration(seconds: 1)),
                        accuracy: 5,
                        altitude: 0,
                        altitudeAccuracy: 0,
                        heading: 0,
                        headingAccuracy: 0,
                        speed: kmh / 3.6,
                        speedAccuracy: 0,
                      ),
                    )
                    .speed *
                3.6)
            .round(),
    ];
  }

  test('a standing car shows 0 although the GPS says a few km/h', () {
    expect(shown([(20, 5.5), (2.9, 0.5), (2, 0), (4.5, 0), (5.2, 0.1)]).sublist(1, 4), [0, 0, 0]);
    // Said to creep at 6 km/h, but the place stays.
    expect(shown([for (var i = 0; i < 8; i++) (6, 0.1)]).last, 0);
  });

  test('a crawl in a jam and starting off stay visible, without flicker', () {
    expect(shown([for (var i = 0; i < 8; i++) (6, 6 / 3.6)]), everyElement(6));
    expect(shown([(0, 0), (4, 1), (6, 1.7), (12, 3.3)]), [0, 0, 6, 12]);
    expect(shown([(8, 2.2), (4, 1.1), (4, 1.1)]), [8, 4, 4], reason: 'only below 3 km/h it stands');
  });

  test('the phone also reports a position that has not moved, else the last speed would stay', () {
    final before = GeolocatorPlatform.instance, asked = _Settings();
    GeolocatorPlatform.instance = asked;
    try {
      for (final system in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = system;
        for (final navigating in [true, false]) {
          LocationService().positions(navigating: navigating);
        }
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
      GeolocatorPlatform.instance = before;
    }
    expect(asked.filters, [0, 0, 0, 0]);
  });

  test('the app gets the 0', () async {
    final location = TestLocation(), got = <Position>[];
    final gps = GpsTracker(
      location,
      onFix: got.add,
      onChange: () {},
      fullAccuracy: () => true,
      simulating: () => false,
      hasPosition: () => true,
    );
    addTearDown(gps.dispose);
    await gps.start();
    location.feed.add(Position.fromMap({...testPosition(50, 10).toJson(), 'speed': 0.7}));
    await pumpEventQueue();
    expect(got.single.speed, 0);
  });
}
