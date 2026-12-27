import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:geolocator/geolocator.dart' show AndroidSettings;
import 'package:navi/logic/gps_tracker.dart';
import 'package:navi/services/location_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

/// A phone whose Google position service refuses, as after "No, thanks".
class _Phone extends GeolocatorPlatform {
  bool locationOn = true;
  bool refuses = true;

  /// forceLocationManager of every stream and last position asked for.
  final streams = <bool>[], lastAsked = <bool>[];
  final _open = <StreamController<Position>>[];

  @override
  Future<bool> isLocationServiceEnabled() async => locationOn;
  @override
  Future<LocationPermission> checkPermission() async => LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async {
    lastAsked.add(forceLocationManager);
    return null;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    final plain = locationSettings is AndroidSettings && locationSettings.forceLocationManager;
    streams.add(plain);
    final c = StreamController<Position>();
    _open.add(c);
    scheduleMicrotask(() {
      if (refuses && !plain) {
        c.addError(const LocationServiceDisabledException());
      } else {
        c.add(testPosition(50, 9));
      }
    });
    return c.stream;
  }
}

void main() {
  late _Phone phone;
  late List<Position> fixes;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GeolocatorPlatform.instance = phone = _Phone();
    fixes = [];
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Future<GpsTracker> start() async {
    final gps = GpsTracker(
      LocationService(),
      onFix: fixes.add,
      onChange: () {},
      fullAccuracy: () => false,
      simulating: () => false,
      hasPosition: () => false,
    );
    addTearDown(gps.dispose);
    await gps.start();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return gps;
  }

  test('declined "Location Accuracy": the GPS of the phone is taken, also at the next start', () async {
    await start();
    expect(phone.streams, [false, true]);
    expect(fixes, hasLength(1));

    phone.streams.clear();
    phone.lastAsked.clear();
    await start(); // the app started again: no new question
    expect(phone.streams, [true]);
    expect(phone.lastAsked, [true]);
  });

  test('where Google gives the position nothing changes', () async {
    phone.refuses = false;
    await start();
    expect(phone.streams, [false]);
    expect(phone.lastAsked, [false]);
    expect(fixes, hasLength(1));
  });

  test('location switched off is no refusal: nothing is remembered', () async {
    phone.locationOn = false;
    expect(await LocationService().fallBackToPlainGps(), isFalse);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('the iPhone is not concerned', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await start();
    expect(phone.streams, [false]);
    expect(await LocationService().fallBackToPlainGps(), isFalse);
  });
}
