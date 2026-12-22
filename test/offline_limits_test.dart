import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10.0);

/// A 2 km route north with one manoeuvre of [type] and [modifier] at 1000 m.
RouteResult _routeWith(String type, [String? modifier]) {
  final json = osrmNorth();
  final legs = ((json['routes'] as List).first as Map)['legs'] as List;
  (legs.first as Map)['steps'] = [
    {
      'distance': 1000.0,
      'duration': 70.0,
      'name': 'Hauptstraße',
      'maneuver': {
        'type': 'depart',
        'location': [10.0, 50.0],
      },
    },
    {
      'distance': 1000.0,
      'duration': 70.0,
      'name': 'Weg',
      'maneuver': {
        'type': type,
        'modifier': ?modifier,
        'location': [10.0, _at(1000).latitude],
      },
    },
    {
      'distance': 0.0,
      'duration': 0.0,
      'name': '',
      'maneuver': {
        'type': 'arrive',
        'location': [10.0, 50.018],
      },
    },
  ];
  return RoutingService.parseOsrm(json, TravelMode.car).first;
}

/// No network at all: every request fails like in a dead spot.
OverpassService _offline() => OverpassService(
  client: MockClient((_) async => throw const SocketException('no network')),
  wait: (_) async {},
);

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  late DateTime now;
  late StorageService storage;
  late SpeedWatch watch;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 9);
    storage = StorageService();
    watch = SpeedWatch(_offline(), storage: storage, now: () => now, onChange: () {}, onOwnCleared: () {});
  });
  tearDown(() => watch.dispose());

  void drive(double m) => watch.update(_at(m), 0, 20, along: m);

  Future<void> begin([RouteResult? route]) async {
    watch.start(route ?? _routeWith('turn', 'right'));
    await _settle();
    drive(300);
  }

  group('without network during the navigation', () {
    test('an own limit can be set and is shown', () async {
      await begin();
      watch.tapSign(50);
      expect(watch.shownLimit, 50);
      drive(600);
      expect(watch.shownLimit, 50);
    });

    test('"Ende" works and shows no number', () async {
      await begin();
      watch.tapSign(50);
      watch.tapSign(liftSign);
      drive(320);
      expect(watch.shownLimit, isNull);
      expect(watch.showsLiftSign, isTrue);
    });

    test('Ortschaft and Ortschaft Ende work', () async {
      await begin();
      watch.startTown();
      expect(watch.inTown, isTrue);
      expect(watch.shownLimit, 50);
      watch.endTown();
      expect(watch.inTown, isFalse);
      expect(watch.shownLimit, isNull);
    });

    test('the limit ends by itself at the turn', () async {
      await begin();
      watch.tapSign(80);
      drive(990);
      expect(watch.own.active, isTrue);
      drive(1020);
      expect(watch.own.active, isFalse);
      expect(watch.shownLimit, isNull);
    });

    test('the stretch is saved and the sign is on the map', () async {
      await begin();
      watch.tapSign(80);
      drive(1020);
      await _settle();
      expect((await storage.ownTrails()), hasLength(1));
      expect(watch.marks, isNotEmpty);
    });

    test('a saved stretch comes back on the next drive', () async {
      await begin();
      watch.tapSign(70);
      drive(900);
      watch.release();
      watch.stop();
      await _settle();
      watch.start(_routeWith('turn', 'right'));
      await _settle();
      drive(500);
      expect(watch.shownLimit, 70);
    });

    test('leaving the route blocks nothing', () async {
      await begin(_routeWith('depart'));
      watch.tapSign(50);
      watch.onRouteState(offRoute: true);
      watch.onRouteState(offRoute: false);
      watch.tapSign(60);
      expect(watch.shownLimit, 60);
      watch.startTown();
      watch.endTown();
      expect(watch.inTown, isFalse);
    });
  });
}
