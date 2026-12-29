import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/road_report.dart';

import 'support/north_drive.dart';

/// "Baustelle weg" means the driver's own side of the road: roadworks saved on
/// the opposite carriageway, some 30 m away, stay.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  RoadReport works(double from, double? to, {double? bearing}) {
    LatLng beside(double m) => LatLng(NorthDrive.at(m).latitude, 9.9996);
    return RoadReport(
      id: '$from-$to',
      kind: ReportKind.roadworks,
      position: beside(from),
      end: to == null ? null : beside(to),
      madeAt: DateTime(2026, 5, 1),
      bearing: bearing,
    );
  }

  /// The car drives north past [saved] and the driver says they are gone.
  void says(List<RoadReport> saved, {required List<RoadReport> left}) {
    northDrive((c, d, a) {
      saved.forEach(c.reports.restore);
      d.to(600);
      expect(DriveActions(c).roadworksGone(), left.length < saved.length);
      expect([for (final r in c.reports.all) r.id], [for (final r in left) r.id]);
    });
  }

  test('saved driving the other way: they stay', () {
    final other = works(800, 400, bearing: 180);
    says([other], left: [other]);
  });

  test('no direction saved: start and end tell it', () {
    final other = works(800, 400);
    says([other], left: [other]);
  });

  test('the ones on the own side go, even if the others are nearer', () {
    final other = works(620, 300, bearing: 180), own = works(700, 900, bearing: 0);
    says([other, own], left: [other]);
  });

  test('own side without a saved direction: they go', () => says([works(400, 800)], left: []));

  test('a side road is no opposite carriageway: they go', () => says([works(620, 640, bearing: 90)], left: []));

  test('start and end in one place, no direction: they go', () => says([works(620, 620)], left: []));
}
