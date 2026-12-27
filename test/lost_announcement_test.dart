import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/ahead_plans.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an announcement that never came true waits on the page "Schilder prüfen"', () async {
    SharedPreferences.setMockInitialValues({});
    final c = NaviController();
    addTearDown(c.dispose);
    await c.tripInputs.loaded;
    final now = DateTime.now();
    c.applyPosition(const LatLng(50, 9), heading: 0, speed: 10, time: now);
    DriveActions(c).planAhead(PlanKind.limit, 300, kmh: 70, heard: '70 in 300 Meter', when: now, spokenAt: now);
    expect(c.tripInputs.entries, isEmpty);
    c.game.endTrip();
    final e = c.tripInputs.entries.single;
    expect((e.kind, e.heard), (TripKind.unclear, '70 in 300 Meter'));
    expect(c.tripInputs.asking, isTrue);
  });
}
