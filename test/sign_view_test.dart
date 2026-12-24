import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_game.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_game.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/sign_groups_layer.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:navi/widgets/trip_score_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/harness.dart';

Position _at(int second) => Position(
      latitude: 50.0 + second * 0.00012,
      longitude: 10.0,
      timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: second)),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 14,
      speedAccuracy: 0,
    );

/// Drives north until the car is about 200 m before latitude 50.0035.
Future<void> _freeDrive(FakeGeolocator gps, Future<void> Function() settle) async {
  for (var s = 0; s < 14; s++) {
    gps.positions.add(_at(s));
    await settle();
  }
}

RoadSign _sign(int id, SignKind kind, double lat) =>
    RoadSign(id: id, kind: kind, at: LatLng(lat, 10), bearing: 0);

/// A light over a priority road, a stop sign after it and a third place.
Map<String, Object> _stored({bool on = true}) => {
      'note_settings': '{"ask":false,"send":false}',
      'sign_game': jsonEncode({
        'version': 2,
        'on': on,
        'signs': [
          _sign(1, SignKind.priorityRoad, 50.0035).encode(),
          _sign(2, SignKind.trafficLight, 50.0035).encode(),
          _sign(3, SignKind.stop, 50.0045).encode(),
          _sign(4, SignKind.parking, 50.0055).encode(),
        ],
      }),
    };

Finder get _inColumn => find.descendant(of: find.byType(SignColumn), matching: find.byType(SignIcon));

void main() {
  test('how many signs fit: below the limit, in places of one height', () {
    const plain = TextScaler.noScaling;
    expect(signSlotHeight(plain, 48), 70);
    expect(signSlotHeight(const TextScaler.linear(2), 48), 72, reason: 'the distance grows up to 16 sp');
    final limit = limitRoom(48);
    expect(signSlots(limit + 69, plain, 48, 3), 0);
    expect(signSlots(limit + 70, plain, 48, 3), 1);
    expect(signSlots(limit + 3 * 70, plain, 48, 3), 3);
    expect(signSlots(2000, plain, 48, maxSlotsPortrait), 2);
    expect(signSlots(2000, plain, 48, maxSlotsLandscape), 3);
    expect(signSlots(0, plain, 48, 3), 0);
  });

  test('all signs are 56 dp where the limit and all places fit, else 48 dp', () {
    const none = EdgeInsets.zero, plain = TextScaler.noScaling, big = TextScaler.linear(1.3);
    expect(listSignSizeFor(const Size(760, 360), none, plain), 56);
    expect(listSignSizeFor(const Size(760, 360), none, big), 48);
    expect(listSignSizeFor(const Size(640, 340), none, plain), 48);
    expect(listSignSizeFor(const Size(412, 915), none, plain), 48, reason: 'upright a low row');
    expect(listSignSizeFor(const Size(360, 640), none, plain), 48);
  });


  testWidgets('portrait: the signs stand in a row at the top, beside the limit', (tester) async {
    final handle = tester.ensureSemantics();
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: _stored(), (gps, settle) async {
      await _freeDrive(gps, settle);
      final column = tester.getRect(find.byType(SignColumn));
      final limit = tester.getRect(find.byType(MapLimitSign));
      final menu = tester.getRect(find.byKey(const ValueKey('map-menu-toggle')));
      expect(column.left, 12);
      expect(column.top, inInclusiveRange(menu.bottom, menu.bottom + 8));
      expect(column.bottom, lessThan(915 / 4), reason: 'the map below stays free');
      // Two places: the light with the priority road on its corner, then the stop.
      expect(tester.widgetList<SignIcon>(_inColumn).map((s) => (s.kind, s.size)), [
        (SignKind.trafficLight, 48.0),
        (SignKind.priorityRoad, 24.0),
        (SignKind.stop, 48.0),
      ]);
      expect(tester.getRect(_inColumn.first).left, greaterThan(limit.right));
      expect(tester.getRect(_inColumn.first).top, closeTo(limit.top, 1));
      expect(find.descendant(of: find.byType(SignColumn), matching: find.text('200 m')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Schild auf der Karte: Warnschild: gleich kommt eine Ampel und Vorfahrtsstraße, 200 m')),
          findsOneWidget);
    });
    handle.dispose();
  });

  testWidgets('the limit keeps its place when the signs are behind', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: _stored(), (gps, settle) async {
      await _freeDrive(gps, settle);
      final before = tester.getRect(find.byType(SignColumn));
      expect(_inColumn, findsWidgets);
      for (var s = 14; s < 70; s++) {
        gps.positions.add(_at(s));
        await settle();
      }
      expect(_inColumn, findsNothing);
      expect(tester.getRect(find.byType(SignColumn)), before);
    });
  });

  testWidgets('game off: no signs, neither in the column nor on the map', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: _stored(on: false),
        (gps, settle) async {
      await _freeDrive(gps, settle);
      expect(find.byType(MapLimitSign), findsOneWidget);
      expect(find.byType(SignIcon), findsNothing);
      expect(tester.widget<SignGroupsLayer>(find.byType(SignGroupsLayer)).signs, isEmpty);
    });
  });

  for (final size in [const Size(360, 640), const Size(760, 360)]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('$size x$scale: a sign fits and covers nothing', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await runNavi(tester, size, FakeServers(), prefs: _stored(), (gps, settle) async {
          await _freeDrive(gps, settle);
          expect(_inColumn, findsWidgets);
          final column = tester.getRect(find.byType(SignColumn));
          for (final other in [
            find.byKey(const ValueKey('map-menu-toggle')),
            find.byType(Speedometer),
            find.byTooltip('Freie Fahrt beenden'),
          ]) {
            expect(column.overlaps(tester.getRect(other)), isFalse, reason: '$other');
          }
          expect((Offset.zero & size).contains(column.bottomRight - const Offset(1, 1)), isTrue);
        });
      });
    }
  }

  testWidgets('portrait: the open menu hides the column, closing brings it back', (tester) async {
    await runNavi(tester, const Size(360, 640), FakeServers(), prefs: _stored(), (gps, settle) async {
      await _freeDrive(gps, settle);
      double shown() => tester
          .widget<AnimatedOpacity>(
              find.ancestor(of: find.byType(SignColumn), matching: find.byType(AnimatedOpacity)).first)
          .opacity;
      expect(shown(), 1);
      await openMenu(tester, settle);
      expect(shown(), 0);
      expect(tester.widget<RawScrollbar>(find.byType(RawScrollbar)).thumbVisibility, isTrue,
          reason: 'one sees that the menu scrolls');
      await openMenu(tester, settle);
      expect(shown(), 1);
    });
  });

  testWidgets('menu: the switch stands under the microphone and needs it', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: _stored(on: false),
        (gps, settle) async {
      await _freeDrive(gps, settle);
      await openMenu(tester, settle);
      final title = find.text(GameTexts.switchTitle);
      expect(find.text(GameTexts.needsMic), findsOneWidget);
      expect(tester.getRect(title).top, greaterThan(tester.getRect(find.text('Mikrofon')).bottom));
      await tester.tap(title);
      await settle();
      final stored = await SharedPreferences.getInstance();
      expect(jsonDecode(stored.getString('sign_game')!)['on'], isFalse);
    });
  });

  testWidgets('map: signs of one place stand side by side, the light first', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: _stored(), (gps, settle) async {
      await _freeDrive(gps, settle);
      final onMap = tester
          .widgetList<SignIcon>(
              find.descendant(of: find.byType(SignGroupsLayer), matching: find.byType(SignIcon)))
          .map((s) => (s.kind, s.size))
          .toList();
      expect(onMap, containsAllInOrder([(SignKind.trafficLight, 32.0), (SignKind.priorityRoad, 32.0)]));
    });
  });

  group('end of the trip', () {
    var car = ValueNotifier<DriveState>((navigating: false, free: false, speed: 0));
    Future<SignGame> game(WidgetTester tester) async {
      car = ValueNotifier((navigating: false, free: false, speed: 0));
      SharedPreferences.setMockInitialValues({});
      final game = SignGame(storage: StorageService());
      addTearDown(game.dispose);
      await game.setOn(true);
      await tester.pumpWidget(MaterialApp(
          home: Stack(children: [
        TripScoreWindow(game: game, drive: car, state: () => car.value),
      ])));
      return game;
    }

    testWidgets('a trip with points opens the window, Schließen ends it', (tester) async {
      final handle = tester.ensureSemantics();
      final g = await game(tester);
      await g.add([SignKind.stop], const LatLng(50, 10), 0);
      await g.add([SignKind.curve], const LatLng(50.01, 10), 0);
      g.endTrip();
      await tester.pumpAndSettle();
      expect(find.text('2 Punkte'), findsOneWidget);
      expect(find.text('Diese Fahrt: 2 Schilder'), findsOneWidget);
      expect(find.bySemanticsLabel(GameTexts.endSpoken(2)), findsOneWidget);
      await tester.tap(find.text(GameTexts.endCloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(g.tripScore, isNull);
      handle.dispose();
    });

    testWidgets('a trip without points stays quiet', (tester) async {
      final g = await game(tester);
      g.endTrip();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    Future<SignGame> shown(WidgetTester tester) async {
      final g = await game(tester);
      await g.add([SignKind.stop], const LatLng(50, 10), 0);
      g.endTrip();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      return g;
    }

    Future<void> gone(WidgetTester tester, SignGame g) async {
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(g.tripScore, isNull);
    }

    testWidgets('the window goes by itself after 20 seconds', (tester) async {
      final g = await shown(tester);
      await tester.pump(const Duration(seconds: 18));
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await gone(tester, g);
    });

    for (final (what, state) in [
      ('the car drives off', (navigating: false, free: false, speed: 3.0)),
      ('a free drive starts', (navigating: false, free: true, speed: 0.0)),
      ('a navigation starts', (navigating: true, free: false, speed: 0.0)),
    ]) {
      testWidgets('the window goes at once when $what', (tester) async {
        final g = await shown(tester);
        car.value = (navigating: false, free: false, speed: 2.0);
        await tester.pump();
        expect(find.byType(AlertDialog), findsOneWidget, reason: 'walking pace is not driving');
        car.value = state;
        await gone(tester, g);
      });
    }

    Future<SignGame> endedRolling(WidgetTester tester) async {
      final g = await game(tester);
      await g.add([SignKind.stop], const LatLng(50, 10), 0);
      car.value = (navigating: false, free: false, speed: 8.0);
      g.endTrip();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      return g;
    }

    testWidgets('ended while rolling: the points show once the car stands', (tester) async {
      await endedRolling(tester);
      car.value = (navigating: false, free: false, speed: 0.5);
      await tester.pump(const Duration(seconds: 3));
      car.value = (navigating: false, free: false, speed: 5.0); // rolls on
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(AlertDialog), findsNothing);
      car.value = (navigating: false, free: false, speed: 0);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.pump(const Duration(seconds: 21));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final (what, wait, state) in [
      ('a new drive started', Duration.zero, (navigating: false, free: true, speed: 0.0)),
      ('ten minutes passed', const Duration(minutes: 11), (navigating: false, free: false, speed: 0.0)),
    ]) {
      testWidgets('ended while rolling: no points once $what', (tester) async {
        final g = await endedRolling(tester);
        await tester.pump(wait);
        car.value = state;
        await tester.pump(const Duration(seconds: 6));
        await gone(tester, g);
      });
    }

    testWidgets('dismissing the points in the game closes the window', (tester) async {
      final g = await shown(tester);
      g.dismissTripScore();
      await gone(tester, g);
    });

    test('the line of the trip: one and many, empty parts left out', () {
      expect(GameTexts.tripDetail(1, 1), 'Diese Fahrt: 1 Schild, 1 Korrektur');
      expect(GameTexts.tripDetail(9, 3), 'Diese Fahrt: 9 Schilder, 3 Korrekturen');
      expect(GameTexts.tripDetail(0, 2), 'Diese Fahrt: 2 Korrekturen');
      expect(GameTexts.tripDetail(0, 0), isNull);
      expect(GameTexts.tripDetailRead(9, 3), 'Diese Fahrt: 9 Schilder und 3 Korrekturen.');
    });
  });
}
