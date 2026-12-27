import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/models.dart';
import 'package:navi/services/instructions.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/widgets/curve_symbol.dart';
import 'package:navi/widgets/led_lamps.dart';
import 'package:navi/widgets/maneuver_icon.dart';
import 'package:navi/widgets/roundabout_symbol.dart';

import 'support/pack_writer.dart';

const _here = LatLng(50, 10);
RouteStep _step(String type, [String? modifier, double along = 0]) => RouteStep(
  maneuver: Maneuver(type: type, modifier: modifier, location: _here),
  name: 'X',
  distance: 100,
  duration: 10,
  alongRoute: along,
);

/// A roundabout as the server answers it: in from the south, out to [out]
/// (metres north, east). The server names only the side of the first turn.
RouteResult _online((double, double) out, {bool leaves = true}) {
  List<double> p(double n, double e) => [10 + e / 71700, 50 + n / 111200];
  final (n, e) = out;
  final a = p(-300, 0), b = p(-20, 0), c = p(n * 20, e * 20), d = p(n * 300, e * 300);
  Map<String, dynamic> step(String type, List<double> at, [String? m]) => {
    'distance': 100.0,
    'duration': 10.0,
    'name': 'X',
    'maneuver': {'type': type, 'location': at, 'modifier': ?m, if (type == 'roundabout') 'exit': 2},
  };
  return RoutingService.parseOsrm({
    'code': 'Ok',
    'routes': [
      {
        'distance': 600.0,
        'duration': 60.0,
        'geometry': {
          'coordinates': [a, b, p(0, 20), if (n > 0 || e < 0) p(20, 0), c, d],
        },
        'legs': [
          {
            'steps': [
              step('depart', a),
              step('roundabout', b, 'right'),
              if (leaves) step('exit roundabout', c, 'right'),
              step('arrive', d),
            ],
          },
        ],
      },
    ],
  }, TravelMode.car).first;
}

void main() {
  test('every sign points to the side the text names, and to none without one', () {
    const left = {'fork_left', 'ramp_left', 'turn_left', 'turn_slight_left', 'turn_sharp_left'};
    const right = {'fork_right', 'ramp_right', 'turn_right', 'turn_slight_right', 'turn_sharp_right'};
    for (final type in [
      'turn',
      'end of road',
      'continue',
      'new name',
      'merge',
      'fork',
      'on ramp',
      'off ramp',
      'notification',
    ]) {
      for (final m in [null, 'straight', 'left', 'slight left', 'sharp left', 'right', 'slight right', 'sharp right']) {
        final step = _step(type, m), text = instructionFor(step).toLowerCase(), icon = iconNameFor(step.maneuver);
        final side = text.contains('links') ? left : (text.contains('rechts') ? right : {'straight'});
        expect(side, contains(icon), reason: '$type $m: "$text"');
      }
    }
  });

  test('"Dann" only for what comes at once and needs something done', () {
    final step = _step('turn', 'left', 1000);
    expect(showsThen(step, _step('turn', 'right', 1150), quiet: false), isTrue);
    expect(showsThen(step, _step('turn', 'right', 1250), quiet: false), isFalse);
    expect(showsThen(step, _step('new name', 'slight right', 1050), quiet: false), isFalse);
    expect(showsThen(step, _step('turn', 'uturn', 1050), quiet: true), isFalse);
    expect(showsThen(step, null, quiet: false), isFalse);
  });

  group('roundabout', () {
    test('the way out is measured on the route, not taken from the server', () {
      for (final (out, angle) in [((1.0, 0.0), 0.0), ((0.0, -1.0), -90.0), ((0.0, 1.0), 90.0)]) {
        final steps = _online(out).steps;
        expect(steps[1].maneuver.exitAngle, closeTo(angle, 6), reason: '$out');
        expect(steps[2].maneuver.exitAngle, closeTo(angle, 6), reason: '$out');
        expect(steps[1].maneuver.exit, 2);
      }
      expect(_online((1, 0), leaves: false).steps[1].maneuver.exitAngle, isNull);
    });

    test('a saved route keeps it', () {
      final m = _online((0, -1)).steps[1].maneuver;
      expect(Maneuver.fromJson(m.toJson()).exitAngle, m.exitAngle);
      expect(Maneuver.fromJson({'t': 'roundabout', 'lat': 50.0, 'lon': 10.0}).exitAngle, isNull);
    });

    test('eight directions are drawn, back beside the way in', () {
      expect(
        [
          for (final a in [null, 4.0, 60.0, -100.0, 178.0, -179.0]) RoundaboutSymbol.drawn(a),
        ],
        [null, 0, 45, -90, -150, -150],
      );
    });

    testWidgets('its number stands in the large sign only', (tester) async {
      const m = Maneuver(type: 'roundabout', exit: 3, exitAngle: -90, location: _here);
      for (final (size, found) in [(48.0, findsOneWidget), (24.0, findsNothing)]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: ManeuverIcon(m, size: size, color: Colors.white),
            ),
          ),
        );
        expect(find.byType(RoundaboutSymbol), findsOneWidget);
        expect(find.text('3'), found);
      }
    });
  });

  test('the phone: exit angle of a roundabout, and joining from either side', () {
    final tmp = Directory.systemTemp.createTempSync('navi_arrows');
    addTearDown(() => tmp.deleteSync(recursive: true));
    RouteResult route(List<TestWay> ways, LatLng from, LatLng to) {
      writePack('${tmp.path}/a.pack', ways);
      return OfflineRouter.calculate(['${tmp.path}/a.pack'], [from, to], null, 60).route!;
    }

    const circle = {'highway': 'secondary', 'junction': 'roundabout'};
    const ways = [
      TestWay(1, [(-500, 0), (-30, 0)], name: 'Süd'),
      TestWay(2, [(-30, 0), (0, 30)], tags: circle),
      TestWay(3, [(0, 30), (30, 0)], tags: circle),
      TestWay(4, [(30, 0), (0, -30)], tags: circle),
      TestWay(5, [(0, -30), (-30, 0)], tags: circle),
      TestWay(7, [(30, 0), (500, 0)], name: 'Nord'),
      TestWay(8, [(0, -30), (0, -500)], name: 'West'),
    ];
    expect(route(ways, at(-500, 0), at(500, 0)).steps[1].maneuver.exitAngle, closeTo(0, 2));
    expect(route(ways, at(-500, 0), at(0, -500)).steps[1].maneuver.exitAngle, closeTo(-90, 2));

    // The motorway runs north; the ramp joins from the east or the west, its
    // last bend always goes the same way as in a clover leaf.
    for (final (east, side) in [(100, 'slight left'), (-100, 'slight right')]) {
      final r = route(
        [
          const TestWay(1, [(-1000, 0), (0, 0)], tags: {'highway': 'motorway'}, ref: 'A 1'),
          const TestWay(2, [(0, 0), (3000, 0)], tags: {'highway': 'motorway'}, ref: 'A 1'),
          TestWay(3, [(-400, east), (0, 0)], tags: const {'highway': 'motorway_link'}),
        ],
        at(-400, east),
        at(3000, 0),
      );
      final merge = r.steps.firstWhere((s) => s.maneuver.type == 'merge');
      expect(merge.maneuver.modifier, side);
    }
  });

  testWidgets('the curve lamp names no side: it does not know it', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LedLamps(compact: false, tooFast: false, tooFastBlink: false, curve: true, hazard: false),
      ),
    );
    expect(find.byType(CurveSymbol), findsOneWidget);
    expect(find.byIcon(Icons.turn_slight_right), findsNothing);
  });
}
