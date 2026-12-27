import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/widgets/sign_column.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/speed_widgets.dart';
import 'package:navi/widgets/time_board.dart';

import 'support/harness.dart';

/// The font of the phone: the square test font is twice as wide.
Future<void> _loadRoboto() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final file in ['Roboto-Regular.ttf', 'Roboto-Black.ttf']) {
    loader.addFont(Future.value(ByteData.view(File('$dir/$file').readAsBytesSync().buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadRoboto);

  test('the rest is rounded up in finer steps towards the end, never 0', () {
    expect(restMeters(1810), 1900);
    expect(restMeters(801), 850);
    expect(restMeters(74), 80);
    expect(restMeters(0), 10);
    expect(restSpokenMeters(742), 800);
  });

  testWidgets('a limit with a length shows what is left below the sign, counting down', (tester) async {
    final handle = tester.ensureSemantics();
    Future<void> show(double? left, [TimeWindow? window]) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 72,
              child: MapLimitSign(limit: 80, own: true, size: 48, left: left, window: window),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(1180);
    expect(find.text('noch 1,2 km'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(RestBoard)).dy,
      greaterThan(tester.getBottomLeft(find.byType(SpeedLimitSign)).dy),
    );
    expect(find.bySemanticsLabel(RegExp('Limit 80 gilt noch 1,2 Kilometer')), findsOneWidget);
    await show(780);
    expect(find.text('noch 800 m'), findsOneWidget);
    // With hours too: the length right below the sign, the hours below it.
    await show(780, const TimeWindow(6 * 60, 22 * 60));
    expect(
      tester.getTopLeft(find.byType(TimeBoard)).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(RestBoard)).dy + 4),
    );
    await show(null);
    expect(find.byType(RestBoard), findsNothing);
    handle.dispose();
  });

  testWidgets('the letters of the board are 14 sp, only narrowed', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: RestBoard(left: 1180))));
    expect(tester.widget<Text>(find.text('noch 1,2 km')).style!.fontSize, 14);
    final board = tester.getRect(find.byType(RestBoard));
    expect(board.size, const Size(72, 22));
    final text = tester.getRect(find.text('noch 1,2 km'));
    expect(text.left, greaterThanOrEqualTo(board.left));
    expect(text.right, lessThanOrEqualTo(board.right));
  });

  test('two boards under the limit cost one place where the room is tight', () {
    const plain = TextScaler.noScaling;
    expect(signSlots(320, plain, 56, 3), 3);
    expect(signSlots(320, plain, 56, 3, twoBoards: true), 2);
  });

  testWidgets('a sign with a length counts down in the list once the car is at it', (tester) async {
    Map<String, Object> stored() => {
      'note_settings': '{"ask":false,"send":false}',
      'sign_game': jsonEncode({
        'version': 2,
        'on': true,
        'signs': [
          jsonEncode({'id': 0, 'kind': 'wildlife', 'lat': 50.0005, 'lon': 10.0, 'bearing': 0, 'length': 1200}),
        ],
      }),
    };
    await runNavi(tester, const Size(412, 915), FakeServers(), prefs: stored(), (gps, settle) async {
      for (var s = 0; s < 14; s++) {
        gps.positions.add(
          Position(
            latitude: 50 + s * 0.00012,
            longitude: 10,
            timestamp: DateTime(2026, 12, 22, 10).add(Duration(seconds: s)),
            accuracy: 5,
            altitude: 0,
            altitudeAccuracy: 0,
            heading: 0,
            headingAccuracy: 0,
            speed: 14,
            speedAccuracy: 0,
          ),
        );
        await settle();
      }
      final inList = find.descendant(of: find.byType(SignColumn), matching: find.byType(RestBoard));
      expect(inList, findsOneWidget);
      expect(find.descendant(of: find.byType(SignColumn), matching: find.byType(SignIcon)), findsOneWidget);
      expect(find.textContaining(RegExp(r'^noch (1,1 km|1 km)$')), findsOneWidget);
    });
  });
}
