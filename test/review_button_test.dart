import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/widgets/review_menu_entry.dart';
import 'package:navi/widgets/review_page.dart';
import 'package:navi/widgets/round_button.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';
import 'support/harness.dart';

const _entry = '{"id":0,"kind":"unclear","lat":50.0,"lon":10.0,"t":0,"heard":"Tempo"}';
const _prefs = <String, Object>{
  'note_settings': '{"ask":false,"send":false}',
  'trip_inputs': [_entry],
};

void main() {
  for (final size in const [Size(412, 915), Size(360, 760), Size(760, 360), Size(667, 375)]) {
    testWidgets('$size: parked, the plain map leads to the check page', (tester) async {
      await runNavi(tester, size, FakeServers(), prefs: _prefs, (gps, settle) async {
        gps.positions.add(Position.fromMap(fix(50, 10, speed: 0).toJson()));
        await settle();
        final button = find.byTooltip('Schilder prüfen, 1 noch ungeprüft');
        expect(button, findsOneWidget);
        final all = find.byType(RoundButton);
        final rects = [for (var i = 0; i < all.evaluate().length; i++) tester.getRect(all.at(i))];
        final field = tester.getRect(find.byType(TextField).first),
            me = tester.getRect(find.byTooltip('Mein Standort'));
        for (final (i, r) in rects.indexed) {
          expect(rects.skip(i + 1).any(r.overlaps), isFalse);
          expect(r.overlaps(field), isFalse);
          expect(r.top, greaterThanOrEqualTo(0));
          expect(me.right, greaterThanOrEqualTo(r.right), reason: 'my location stays in the corner');
          expect(me.bottom, greaterThanOrEqualTo(r.bottom), reason: 'my location stays in the corner');
        }
        await tester.tap(button);
        await settle();
        expect(find.byType(ReviewPage), findsOneWidget);
      });
    });
  }

  testWidgets('without open entries there is no button', (tester) async {
    await runNavi(tester, const Size(412, 915), FakeServers(), (gps, settle) async {
      expect(find.byIcon(Icons.fact_check_outlined), findsNothing);
      expect(find.byType(ReviewButton), findsNothing);
    });
  });

  test('a free drive that ends by a long stop asks to check again', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues(_prefs);
    var now = DateTime(2026, 12, 23, 14);
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      now: () => now,
    );
    await c.tripInputs.loaded;
    void drive(double speed, int seconds) {
      for (var i = 0; i < seconds; i++) {
        now = now.add(const Duration(seconds: 1));
        c.free.feed(const LatLng(50, 10), 0, speed, car: true, time: now);
      }
    }

    drive(10, 15);
    expect(c.free.active, isTrue);
    expect(c.tripInputs.asking, isFalse);
    drive(0, 60); // a traffic light
    expect(c.tripInputs.asking, isFalse);
    drive(0, 130);
    expect(c.free.active, isFalse);
    expect(c.tripInputs.asking, isTrue);
    c.dispose();
  });
}
