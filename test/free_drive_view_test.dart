import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/widgets/time_board.dart';
import 'package:navi/texts_free.dart';
import 'package:navi/widgets/drive_action_bar.dart';
import 'package:navi/widgets/free_drive_overlay.dart';
import 'package:navi/widgets/osm_attribution.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/speedometer.dart';
import 'package:navi/widgets/sign_groups_layer.dart';

import 'package:navi/texts.dart';
import 'package:navi/widgets/destination_sheet.dart';

import 'support/harness.dart';

Position _at(double lat, int second, {double speed = 14}) => Position(
  latitude: lat,
  longitude: 10.0,
  timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: second)),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: 0,
);

Future<void> _freeDrive(FakeGeolocator gps, Future<void> Function() settle) async {
  for (var s = 0; s < 14; s++) {
    gps.positions.add(_at(50.0 + s * 0.00012, s));
    await settle();
  }
}

void main() {
  for (final size in [const Size(360, 760), const Size(760, 360)]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('free drive view $size x$scale: strip, buttons, no overflow', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final errors = <String>[];
        await runNavi(tester, size, FakeServers(), (gps, settle) async {
          final old = FlutterError.onError;
          FlutterError.onError = (d) => errors.add(
            d
                .toString()
                .split('\n')
                .where((l) => l.contains('widget') || l.contains('.dart') || l.contains('overflowed'))
                .take(4)
                .join(' | '),
          );
          expect(find.byType(FreeDriveOverlay), findsNothing);
          await _freeDrive(gps, settle);
          expect(find.byType(FreeDriveOverlay), findsOneWidget);
          expect(find.text(FreeDriveTexts.title), findsOneWidget);
          expect(find.text(FreeDriveTexts.detail), findsOneWidget);
          expect(find.byType(Speedometer), findsOneWidget);
          expect(find.byType(DriveActionBar), findsOneWidget);
          expect(find.byTooltip(FreeDriveTexts.searchTooltip), findsOneWidget);
          expect(find.byTooltip(FreeDriveTexts.endTooltip), findsOneWidget);
          expect(find.text('Ankunft'), findsNothing, reason: 'no arrival bar without a destination');
          FlutterError.onError = old;
          expect(errors, isEmpty);
        });
      });
    }
  }

  testWidgets('landscape: the board with hours keeps 16 dp from the end button', (tester) async {
    await runNavi(tester, const Size(760, 360), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      final c = tester.widget<FreeDriveOverlay>(find.byType(FreeDriveOverlay)).controller;
      final h = DateTime.now().hour;
      c.limits.tapSign(80, window: TimeWindow(((h + 23) % 24) * 60, ((h + 2) % 24) * 60));
      await settle();
      final board = find.byWidgetPredicate((w) => w is TimeBoard && !w.short);
      expect(board, findsOneWidget);
      final gap = tester.getTopLeft(find.byTooltip(FreeDriveTexts.endTooltip)).dy - tester.getBottomLeft(board).dy;
      expect(gap, greaterThanOrEqualTo(16));
    });
  });

  testWidgets('the end button ends the free drive without asking; the signs layers go with it', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      expect(find.byType(SignGroupsLayer), findsOneWidget);
      await tester.tap(find.byTooltip(FreeDriveTexts.endTooltip));
      await settle();
      expect(find.byType(FreeDriveOverlay), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SignGroupsLayer), findsNothing);
    });
  });

  testWidgets('the open menu stays open while the car drives on', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      await openMenu(tester, settle);
      expect(find.text(Texts.menuMapView), findsOneWidget);
      gps.positions.add(_at(50.0 + 14 * 0.00012, 14));
      await settle();
      expect(find.text(Texts.menuMapView), findsOneWidget);
    });
  });

  testWidgets('the search button opens the search without ending the free drive', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      await tester.tap(find.byTooltip(FreeDriveTexts.searchTooltip));
      await settle();
      expect(find.byType(FreeDriveOverlay), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onTap!(
        const TapPosition(Offset.zero, Offset.zero),
        const LatLng(50, 10),
      );
      await settle();
      expect(find.byType(FreeDriveOverlay), findsOneWidget);
    });
  });

  testWidgets('closing the destination while driving brings the drive view and the position back', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      await tester.tap(find.byTooltip(FreeDriveTexts.searchTooltip));
      await settle();
      FlutterMap map() => tester.widget<FlutterMap>(find.byType(FlutterMap));
      map().options.onLongPress!(const TapPosition(Offset.zero, Offset.zero), const LatLng(50.01, 10));
      await settle();
      await settle();
      expect(find.byType(FreeDriveOverlay), findsNothing, reason: 'the preview shows');
      await tester.tap(find.byTooltip('Löschen'));
      await settle();
      expect(find.byType(FreeDriveOverlay), findsOneWidget);
      expect(map().mapController!.camera.center.latitude, closeTo(50.0016, 0.002));
    });
  });

  testWidgets('small screen: the map buttons never cover the search field or the sheet', (tester) async {
    await runNavi(tester, const Size(360, 640), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      await tester.tap(find.byTooltip(FreeDriveTexts.searchTooltip));
      await settle();
      tester.widget<FlutterMap>(find.byType(FlutterMap)).options.onLongPress!(
        const TapPosition(Offset.zero, Offset.zero),
        const LatLng(50.01, 10),
      );
      await settle();
      await settle();
      final sheet = tester.getRect(find.byType(DestinationSheet)), field = tester.getRect(find.byTooltip('Löschen'));
      final me = tester.getRect(find.byTooltip('Mein Standort'));
      for (final tip in ['Mein Standort', Texts.legendOpen, Texts.mapViewTooltip]) {
        final button = tester.getRect(find.byTooltip(tip));
        expect(button.top, greaterThanOrEqualTo(field.bottom), reason: tip);
        expect(button.bottom, lessThanOrEqualTo(sheet.top), reason: tip);
        expect(me.right >= button.right && me.bottom >= button.bottom, isTrue, reason: 'my location in the corner');
      }
    });
  });

  testWidgets('a screen reader hears whether the limit is the own one or from the map', (tester) async {
    final handle = tester.ensureSemantics();
    Widget sign(bool own) => MaterialApp(
      home: Center(child: MapLimitSign(limit: 30, own: own)),
    );
    await tester.pumpWidget(sign(true));
    expect(find.bySemanticsLabel('Dein Limit 30. Von dir eingetragen.'), findsOneWidget);
    await tester.pumpWidget(sign(false));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Tempolimit laut OpenStreetMap: 30'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('without driving and without a navigation the map has no sign layers', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      gps.positions.add(_at(50.0, 0, speed: 0));
      await settle();
      expect(find.byType(SignGroupsLayer), findsNothing);
      expect(find.byType(FreeDriveOverlay), findsNothing);
    });
  });

  test('no text of the free drive is taken for a voice command', () {
    for (final t in [
      FreeDriveTexts.title,
      FreeDriveTexts.detail,
      FreeDriveTexts.semantics,
      FreeDriveTexts.endedSemantics,
      FreeDriveTexts.searchTooltip,
      FreeDriveTexts.endTooltip,
    ]) {
      expect(parseVoiceCommand(t), isNull, reason: t);
    }
  });

  testWidgets('portrait: the map notice sits right above the speedometer, search and end have room', (tester) async {
    await runNavi(tester, const Size(360, 760), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      final notice = tester.getRect(find.byType(OsmAttribution));
      final tacho = tester.getRect(find.byType(Speedometer));
      final bar = tester.getRect(find.byType(DriveActionBar));
      expect(notice.bottom, closeTo(tacho.top - 8, 1.5));
      expect(notice.left, 12);
      expect(notice.overlaps(bar), isFalse);
      final search = tester.getRect(find.byTooltip(FreeDriveTexts.searchTooltip));
      final end = tester.getRect(find.byTooltip(FreeDriveTexts.endTooltip));
      expect(search.left - end.right, greaterThanOrEqualTo(12));
      final menu = tester.getRect(find.byKey(const ValueKey('map-menu-toggle')));
      expect(end.left, 12);
      expect(menu.right, 360 - 12);
    });
  });

  testWidgets('landscape: the map notice stays clear of the buttons, the column and the end button', (tester) async {
    await runNavi(tester, const Size(760, 360), FakeServers(), (gps, settle) async {
      await _freeDrive(gps, settle);
      final notice = tester.getRect(find.byType(OsmAttribution));
      final bar = tester.getRect(find.byType(DriveActionBar));
      final end = tester.getRect(find.byTooltip(FreeDriveTexts.endTooltip));
      expect(notice.overlaps(bar), isFalse);
      expect(notice.overlaps(end), isFalse);
      expect(notice.left, greaterThanOrEqualTo(bar.right));
    });
  });
}
