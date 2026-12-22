import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/limit_turn.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/tempo_sign.dart';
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

/// No map data (the server fails), so only the manoeuvres of the route count.
OverpassService _noData() => OverpassService(
  client: MockClient((_) async => jsonResponse({'remark': 'runtime error'})),
  wait: (_) async {},
);

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  signTests();
  late DateTime now;
  late StorageService storage;
  late SpeedWatch watch;
  late int cleared, changes;

  SpeedWatch build({OverpassService? service}) => SpeedWatch(
    service ?? _noData(),
    storage: storage,
    now: () => now,
    onChange: () => changes++,
    onOwnCleared: () => cleared++,
    blinkFor: const Duration(seconds: 10),
  );

  void drive(double m) => watch.update(_at(m), 0, 20, along: m);

  Future<void> limitOn(
    RouteResult route, {
    double at = 500,
    int sign = 50,
  }) async {
    watch.start(route);
    await _settle();
    drive(at);
    watch.tapSign(sign);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 22, 9);
    storage = StorageService();
    cleared = changes = 0;
    watch = build();
  });
  tearDown(() => watch.dispose());

  group('"Ende" shows no number', () {
    test('after a spoken 50 and "Ende" no limit with a number is left, in any road class', () async {
      for (final speed in [10.0, 25.0, 33.0]) {
        // 36, 90 and 119 km/h: the road class is guessed from the speed
        watch.start(_routeWith('depart'));
        await _settle();
        watch.update(_at(300), 0, speed, along: 300);
        watch.tapSign(50);
        watch.tapSign(liftSign);
        watch.update(_at(320), 0, speed, along: 320);
        expect(watch.shownLimit, isNull, reason: 'speed $speed');
        expect(watch.over, isFalse);
        watch.release();
      }
    });

    test('the OpenStreetMap value of before does not come back', () async {
      final service = OverpassService(
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [
              {
                'type': 'way',
                'id': 1,
                'tags': {'highway': 'primary', 'maxspeed': '70'},
                'geometry': [
                  for (var i = 0; i <= 10; i++)
                    {'lat': 50.0 + 0.0018 * i, 'lon': 10.0},
                ],
              },
            ],
          }),
        ),
        wait: (_) async {},
      );
      watch = build(service: service);
      watch.start(_routeWith('depart'));
      await _settle();
      watch.update(_at(300), 0, 20, along: 300);
      watch.update(_at(310), 0, 20, along: 310);
      expect(watch.shownLimit, 70);
      watch.tapSign(liftSign);
      watch.update(_at(330), 0, 20, along: 330);
      expect(watch.shownLimit, isNull);
      expect(watch.over, isFalse);
    });

    test(
      'the lifting sign stands for 5 s in its place, then the place is empty',
      () async {
        await limitOn(_routeWith('depart'));
        watch.tapSign(liftSign);
        expect(watch.showsLiftSign, isTrue);
        now = now.add(const Duration(seconds: 6));
        expect(watch.showsLiftSign, isFalse);
      },
    );

    test('a saved limit "lifting" from before the change is taken up without its number', () async {
      await storage.setOwnLimit(liftSign, 100, now);
      watch.start(_routeWith('depart'));
      await _settle();
      expect(watch.own.sign, liftSign);
      expect(watch.shownLimit, isNull);
    });

    test(
      'a remembered lifting stretch is set again without a number',
      () async {
        watch.start(_routeWith('depart'));
        await _settle();
        drive(300);
        watch.tapSign(liftSign);
        drive(800);
        watch.tapSign(liftSign);
        watch.stop();
        await _settle();
        watch.start(_routeWith('depart'));
        await _settle();
        drive(400);
        expect(watch.own.sign, liftSign);
        expect(watch.shownLimit, isNull);
      },
    );
  });

  group('the limit ends by itself when the car turns', () {
    for (final turn in const [
      ('turn', 'right'),
      ('turn', 'left'),
      ('turn', 'sharp right'),
      ('turn', 'uturn'),
      ('end of road', 'left'),
      ('off ramp', 'slight right'),
      ('on ramp', 'slight right'),
      ('merge', 'slight left'),
      ('roundabout', 'right'),
      ('rotary', 'left'),
      ('exit roundabout', 'right'),
    ]) {
      test(
        '${turn.$1} ${turn.$2}: gone at once, no blinking, nothing said',
        () async {
          await limitOn(_routeWith(turn.$1, turn.$2));
          drive(990);
          expect(watch.own.active, isTrue);
          drive(1020);
          expect(watch.own.active, isFalse);
          expect(watch.own.blinking, isFalse);
          expect(watch.shownLimit, isNull);
          expect(watch.showsLiftSign, isTrue);
          expect(cleared, 0); // not a tap of the driver
        },
      );
    }

    for (final keep in const [
      ('new name', null),
      ('continue', 'straight'),
      ('turn', 'slight left'),
      ('turn', 'slight right'),
      ('turn', 'straight'),
      ('fork', 'slight left'),
      ('fork', 'slight right'),
    ]) {
      test('${keep.$1} ${keep.$2}: the limit stays', () async {
        await limitOn(_routeWith(keep.$1, keep.$2));
        drive(1100);
        drive(1500);
        expect(watch.own.sign, 50);
      });
    }

    test('a lifted limit ("Ende") ends as well, and the stretch closes at the turn', () async {
      await limitOn(_routeWith('turn', 'right'), sign: liftSign);
      drive(1030);
      expect(watch.own.active, isFalse);
      await _settle();
      final saved = (await storage.ownTrails()).single;
      expect(saved.to!.latitude, closeTo(_at(1000).latitude, 1e-6));
    });

    test('not before the car is 15 m past the turn: GPS noise at the junction does nothing', () async {
      await limitOn(_routeWith('turn', 'right'));
      drive(1000);
      drive(1008);
      drive(995);
      expect(watch.own.active, isTrue);
      drive(1016);
      expect(watch.own.active, isFalse);
    });

    test('a limit set after the turn stays', () async {
      watch.start(_routeWith('turn', 'right'));
      await _settle();
      drive(1040);
      watch.tapSign(30);
      drive(1500);
      expect(watch.own.sign, 30);
    });

    test('a limit set just after the turn, before the margin, stays', () async {
      watch.start(_routeWith('turn', 'right'));
      await _settle();
      drive(1005);
      watch.tapSign(30);
      drive(1030);
      expect(watch.own.sign, 30);
    });

    test('a limit set just before the turn ends at it', () async {
      watch.start(_routeWith('turn', 'right'));
      await _settle();
      drive(990);
      watch.tapSign(30);
      drive(1030);
      expect(watch.own.active, isFalse);
    });

    test('without a navigation (no route) nothing ends it', () async {
      watch.tapSign(50);
      watch.update(_at(1500), 0, 20);
      expect(
        watch.own.sign,
        isNull,
      ); // no limits loaded without a route: nothing to set
    });

    test(
      'a remembered stretch of an earlier drive ends at a turn as well',
      () async {
        watch.start(_routeWith('depart'));
        await _settle();
        drive(300);
        watch.tapSign(30);
        drive(1800);
        watch.tapSign(30);
        watch.stop();
        await _settle();
        watch.start(_routeWith('turn', 'right'));
        await _settle();
        drive(400);
        expect(watch.own.sign, 30);
        drive(1030);
        expect(watch.own.active, isFalse);
      },
    );

    test(
      'a new route because of a jam, without a turn, keeps the limit',
      () async {
        await limitOn(_routeWith('depart'));
        watch.start(_routeWith('depart'));
        drive(700);
        expect(watch.own.sign, 50);
      },
    );
  });

  group('turning differently from the route', () {
    test('leaving the route ends the limit once', () async {
      await limitOn(_routeWith('depart'));
      watch.onRouteState(offRoute: true);
      expect(watch.own.active, isFalse);
      expect(cleared, 0);
    });

    test('a limit set while still off the route stays', () async {
      await limitOn(_routeWith('depart'));
      watch.onRouteState(offRoute: true);
      watch.tapSign(30);
      watch.onRouteState(offRoute: true);
      expect(watch.own.sign, 30);
    });

    test('back on a route the next leaving ends again', () async {
      await limitOn(_routeWith('depart'));
      watch.onRouteState(offRoute: true);
      watch.onRouteState(offRoute: false);
      watch.tapSign(30);
      watch.onRouteState(offRoute: true);
      expect(watch.own.active, isFalse);
    });

    test('being on the route changes nothing', () async {
      await limitOn(_routeWith('depart'));
      watch.onRouteState(offRoute: false);
      expect(watch.own.sign, 50);
    });
  });

  group('which manoeuvres count', () {
    test('only leaving the road does', () {
      Maneuver m(String t, [String? mod]) =>
          Maneuver(type: t, modifier: mod, location: _at(0));
      expect(endsLimit(m('turn', 'right')), isTrue);
      expect(endsLimit(m('off ramp')), isTrue);
      expect(endsLimit(m('depart')), isFalse);
      expect(endsLimit(m('arrive')), isFalse);
      expect(endsLimit(m('turn', 'slight left')), isFalse);
      expect(endsLimit(m('new name')), isFalse);
    });
  });
}

void signTests() {
  testWidgets('the lifting sign stands in the place of the big sign for 5 s, then it is empty', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Center(child: MapLimitSign(limit: null, lifted: true, liftId: 1))));
    expect(find.byType(TempoSign), findsOneWidget);
    expect(t.widget<TempoSign>(find.byType(TempoSign)).state, TempoSignState.grey);
    await t.pump(const Duration(seconds: 6));
    expect(find.byType(TempoSign), findsNothing);
  });

  testWidgets('a number from the map replaces the lifting sign at once', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Center(child: MapLimitSign(limit: 70, lifted: true, liftId: 1))));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(TempoSign), findsNothing);
    expect(find.text('70'), findsOneWidget);
  });
}
