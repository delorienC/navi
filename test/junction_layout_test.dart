import 'dart:convert';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/widgets/junction_symbol.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_glow.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/speedometer.dart';

import 'support/harness.dart';
import 'support/known_roads.dart';

Position _at(int second) => Position(
  latitude: 50.0 + second * 0.00012,
  longitude: 10.0,
  timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: second)),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 20,
  speedAccuracy: 0,
);

/// A Vorfahrt sign about 100 m ahead of where the drive ends, and a stop sign
/// after it, so the right column has a sign too.
Map<String, Object> stored() => {
  'note_settings': '{"ask":false,"send":false}',
  'sign_game': jsonEncode({
    'version': 2,
    'on': true,
    'signs': [
      RoadSign(id: 1, kind: SignKind.priority, at: const LatLng(50.0027, 10), bearing: 0).encode(),
      RoadSign(id: 2, kind: SignKind.stop, at: const LatLng(50.0032, 10), bearing: 0).encode(),
    ],
  }),
};

/// The test route is a country road (L 3001), not the motorway of the default.
FakeServers servers() => FakeServers()
  ..routeRef = 'L 3001'
  ..overpassWays = [
    {
      'type': 'way',
      'id': 1,
      'tags': {'highway': 'primary', 'maxspeed': '100'},
      'geometry': [
        for (var i = 0; i <= 20; i++) {'lat': 50.0 + 0.001 * i, 'lon': 10.0},
      ],
    },
  ];

Future<void> drive(FakeGeolocator gps, Future<void> Function() settle) async {
  for (var s = 0; s < 14; s++) {
    gps.positions.add(_at(s));
    await settle();
  }
}

Rect _strip(WidgetTester t) {
  final symbol = t.getRect(find.byType(JunctionSymbol));
  final text = t.getRect(find.textContaining('Einmündung').first);
  return symbol.expandToInclude(text);
}

/// The strip where the list has no place for the sign, else the glowing sign
/// in the list and nothing said twice.
void _expectHint(WidgetTester tester, Size size, List<Finder> others) {
  final glow = find.byType(SignGlow);
  if (glow.evaluate().isNotEmpty) {
    expect(glow, findsOneWidget);
    expect(find.descendant(of: find.byType(SignColumn), matching: glow), findsOneWidget);
    expect(find.descendant(of: glow, matching: find.byType(SignIcon)), findsOneWidget);
    expect(find.byType(JunctionSymbol), findsNothing);
    expect(find.textContaining('Einmündung'), findsNothing);
    return;
  }
  final strip = _strip(tester);
  expect((Offset.zero & size).contains(strip.bottomRight - const Offset(1, 1)), isTrue);
  for (final other in others) {
    if (other.evaluate().isEmpty) continue;
    expect(strip.overlaps(tester.getRect(other)), isFalse, reason: '$other');
  }
}

void main() {
  setUp(knowNorthRoad);
  tearDown(forgetRoads);

  for (final size in [const Size(412, 915), const Size(915, 412), const Size(760, 360)]) {
    testWidgets('$size: the sign in the list glows, no strip; after it nothing glows', (tester) async {
      await runNavi(tester, size, servers(), prefs: stored(), (gps, settle) async {
        await drive(gps, settle);
        expect(find.byType(SignGlow), findsOneWidget);
        expect(find.byType(JunctionSymbol), findsNothing);
        for (var s = 14; s < 26; s++) {
          gps.positions.add(_at(s));
          await settle();
        }
        expect(find.byType(SignGlow), findsNothing, reason: 'passed');
        expect(find.byType(JunctionSymbol), findsNothing);
      });
    });
  }

  testWidgets('game off: the list has no signs, so the strip stays', (tester) async {
    final off = stored();
    off['sign_game'] = (off['sign_game']! as String).replaceFirst('"on":true', '"on":false');
    await runNavi(tester, const Size(412, 915), servers(), prefs: off, (gps, settle) async {
      await drive(gps, settle);
      expect(find.byType(SignGlow), findsNothing);
      expect(find.byType(JunctionSymbol), findsOneWidget);
    });
  });

  for (final size in [const Size(360, 640), const Size(760, 360)]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('free drive $size x$scale: the junction hint covers nothing', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await runNavi(tester, size, servers(), prefs: stored(), (gps, settle) async {
          await drive(gps, settle);
          _expectHint(tester, size, [
            find.byType(SignColumn),
            find.byKey(const ValueKey('map-menu-toggle')),
            find.byType(Speedometer),
            find.byTooltip('Freie Fahrt beenden'),
            find.byTooltip('Suchen'),
          ]);
        });
      });

      testWidgets('navigation $size x$scale: the junction hint covers nothing', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await runNavi(tester, size, servers(), prefs: stored(), (gps, settle) async {
          gps.positions.add(fix(50, 10));
          await settle();
          tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
            const TapPosition(Offset.zero, Offset.zero),
            const LatLng(50.01, 10),
          );
          await settle();
          await tester.ensureVisible(find.text('Starten'));
          await tester.tap(find.text('Starten'));
          await settle();
          await drive(gps, settle);
          _expectHint(tester, size, [
            find.byType(SignColumn),
            find.byKey(const ValueKey('map-menu-toggle')),
            find.byType(Speedometer),
          ]);
        });
      });
    }
  }
}
