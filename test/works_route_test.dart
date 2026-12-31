import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10);

/// The answer of a server with two ways to the same place: straight on in 180 s, or a
/// little beside in 200 s.
Map<String, Object?> _two() {
  Map<String, Object?> way(double east, double seconds) => {
    'distance': 3000.0,
    'duration': seconds,
    'geometry': {
      'coordinates': [
        [10.0, 50.0],
        [10.0 + east, 50 + 100 * _metre],
        [10.0 + east, 50 + 2900 * _metre],
        [10.0, 50 + 3000 * _metre],
      ],
    },
    'legs': [
      {'steps': <Object>[]},
    ],
  };
  return {
    'code': 'Ok',
    'routes': [way(0, 180), way(.01, 200)],
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a route of the server takes longer through known roadworks, and the other way comes first', () async {
    SharedPreferences.setMockInitialValues({});
    final router = RoutingService(client: MockClient((_) async => jsonResponse(_two())));
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      router: router,
    );
    Future<List<int>> times() async => [for (final r in await router.route(_at(0), _at(3000))) r.duration.round()];
    expect(await times(), [180, 200]);
    final works = RoadReport(
      id: 'w',
      kind: ReportKind.roadworks,
      position: _at(500),
      end: _at(2500),
      way: [_at(500), _at(1500), _at(2500)],
      bearing: 0,
      kmh: 30,
      madeAt: DateTime.now(),
    );
    c.reports.restore(works);
    // 2 km at 7.5 m/s in place of 16.7.
    final after = await times();
    expect(after.first, 200);
    expect(after.last, closeTo(180 + 2000 / 7.5 - 120, 2));
    c.reports.revert(works.copyWith(madeAt: DateTime.now().subtract(const Duration(days: 30))));
    expect(await times(), [180, 200], reason: 'not confirmed for long: they may be gone');
    c.dispose();
  });
}
