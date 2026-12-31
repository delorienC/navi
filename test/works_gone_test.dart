import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/logic/trip_questions.dart';
import 'package:navi/logic/trip_review.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'support/fake_camera.dart';
import 'support/north_drive.dart';
import 'support/sign_looks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// A drive north past roadworks saved a week ago at 1000 m, with their limit of 60.
  void drive(
    void Function(NaviController c, NorthDrive d, FakeAsync a, FakeCamera camera) body, {
    double? bearing = 0,
    bool on = true,
  }) {
    final camera = FakeCamera();
    northDrive((c, d, a) {
      final w = CameraWatch(camera, now: () => a.getClock(DateTime(2026)).now())..attach(c);
      w.use(on);
      a.flushMicrotasks();
      final before = d.now.subtract(const Duration(days: 7));
      c.reports.restore(
        RoadReport(
          id: 'works',
          kind: ReportKind.roadworks,
          position: NorthDrive.at(1000),
          madeAt: before,
          kmh: 60,
          bearing: bearing,
        ).copyWith(end: bearing == null ? NorthDrive.at(1000) : NorthDrive.at(1400)),
      );
      List<LatLng> line(double from, double to) => [for (var m = from; m <= to; m += 50) NorthDrive.at(m)];
      c.limits.restoreStretches([
        OwnTrail(
          sign: 60,
          kmh: 60,
          roadClass: RoadClass.rural,
          from: NorthDrive.at(1000),
          to: NorthDrive.at(1400),
          startedAt: before,
          endedAt: before.add(const Duration(seconds: 20)),
          path: line(1000, 1400),
        ),
      ]);
      body(c, d, a, camera);
      w.dispose();
      a.flushMicrotasks();
    });
  }

  /// [look] is in view from 40 m before [at] on.
  void see(NorthDrive d, FakeCamera camera, double at, SignLook look) {
    d.to(at - 40);
    camera.road = () => [look];
    d.to(at);
    camera.road = () => const [];
  }

  test('no sign any more: deleted with their limit, told once, asked about after the drive', () {
    drive((c, d, a, camera) {
      d.to(1060);
      expect(c.reports.all, hasLength(1), reason: 'the sign may stand a little behind the mark');
      expect(c.limits.shownLimit, 60);
      d.to(1140);
      expect(c.reports.all, isEmpty);
      expect(c.limits.shownLimit, isNot(60));
      expect(c.mic.banner, 'Baustelle gelöscht');
      d.to(1600);
      expect(c.limits.savedTrails.where((t) => t.kmh == 60), isEmpty);
      final e = c.tripInputs.entries.singleWhere((e) => e.kind == TripKind.gone);
      expect((e.at, e.bearing, e.saved.length), (NorthDrive.at(1000), 0, 2));
      expect(TripEntry.decode(e.encode())!.saved, e.saved, reason: 'survives a restart');
    });
  });

  test('"Noch da" brings them back with their limit, "Ist weg" leaves them deleted', () {
    drive((c, d, a, camera) {
      d.to(1600);
      final review = TripReview(c);
      TripItem item() => review.items().singleWhere((i) => i.entry.kind == TripKind.gone);
      expect(item().plain, isFalse);
      review.confirmAll();
      expect(item().checked, isFalse, reason: '"Alle stimmen" does not answer it');

      review.no(item());
      expect(item().checked, isTrue);
      expect((c.reports.all.single.id, c.reports.all.single.kmh), ('works', 60));
      expect(c.reports.unconfirmed(c.reports.all.single), Duration.zero);
      expect(c.limits.savedTrails.where((t) => t.kmh == 60), hasLength(1));

      review.yes(item()); // another answer
      expect(c.reports.all, isEmpty);
      expect(c.limits.savedTrails.where((t) => t.kmh == 60), isEmpty);
      review.yes(item());
      expect(item().checked, isTrue);
    });
  });

  final there = <String, SignLook>{'the sign of roadworks': shape(SeenSign.roadworks), 'their limit': sign(60)};
  for (final MapEntry(key: name, value: look) in there.entries) {
    test('$name is there: they stay', () {
      for (final at in [800.0, 1000.0, 1080.0]) {
        drive((c, d, a, camera) {
          see(d, camera, at, look);
          d.to(1800);
          expect(c.reports.all.map((r) => r.id), contains('works'), reason: '$name at $at');
          expect(c.tripInputs.entries.where((e) => e.kind == TripKind.gone), isEmpty);
        });
      }
    });
  }

  test('another limit on the way does not keep them', () {
    drive((c, d, a, camera) {
      see(d, camera, 900, sign(100));
      d.to(1600);
      expect(c.reports.all, isEmpty);
    });
  });

  test('they stay if the camera did not see all of the way', () {
    void stays(String why, void Function(NorthDrive d, FakeCamera camera) how, {double? bearing = 0, bool on = true}) =>
        drive(bearing: bearing, on: on, (c, d, a, camera) {
          how(d, camera);
          d.to(1800);
          expect(c.reports.all, hasLength(1), reason: why);
        });
    stays('too dark', (d, camera) {
      d.to(900);
      camera.light = 5;
      d.to(1000);
      camera.light = 110;
    });
    stays('blurred', (d, camera) => camera.sharp = .1);
    stays('a sign that was not read', (d, camera) => see(d, camera, 950, sign(60, sure: .2)));
    stays('the camera is off', (d, camera) {}, on: false);
    stays('the other carriageway', (d, camera) {}, bearing: 180);
    stays('no direction known', (d, camera) {}, bearing: null);
  });
}
