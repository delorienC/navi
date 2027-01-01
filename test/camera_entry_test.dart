import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:navi/logic/camera_watch.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/own_limit.dart';
import 'package:navi/logic/seen_signs.dart';
import 'package:navi/logic/sign_extra.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trip_extras.dart';
import 'package:navi/logic/trip_questions.dart';
import 'package:navi/logic/trip_review.dart';
import 'package:navi/logic/voice_command.dart';
import 'package:navi/logic/voice_control.dart';
import 'package:navi/logic/works_stretch.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/texts_camera.dart';

import 'support/fake_camera.dart';
import 'support/fakes.dart';
import 'support/north_drive.dart';
import 'support/read_signs.dart' show signLimits;
import 'support/sign_looks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<SignLook> seen;

  /// A drive with the camera on; [see] drives past what it is given, from 40 m before
  /// on, and 80 m further.
  void drive(
    void Function(NaviController c, NorthDrive d, FakeAsync a, CameraWatch w, void Function(double at, SignLook) see)
    body, {
    bool game = false,
    OverpassService? roads,
    Uint8List? cut,
  }) {
    final camera = FakeCamera()
      ..road = (() => seen)
      ..cut = cut
      ..photograph = cut;
    seen = [];
    northDrive((c, d, a) {
      c.game.setOn(game);
      final w = CameraWatch(camera, now: () => a.getClock(DateTime(2026)).now())..attach(c);
      w.use(true);
      c.game.seeing = true;
      a.flushMicrotasks();
      body(c, d, a, w, (at, look) {
        d.to(at - 40);
        seen = [look];
        d.to(at);
        seen = [];
        d.to(at + 80);
        a.flushMicrotasks();
      });
      w.dispose();
      a.flushMicrotasks();
    }, overpass: roads);
  }

  test('a limit the camera reads holds as if it had been said, "Falsch" brings back what held before', () {
    drive((c, d, a, w, see) {
      expect(c.mic.on, isFalse);
      see(700, sign(80));
      expect(c.limits.shownLimit, 80);
      expect(c.mic.banner, 'Kamera: Tempo 80');
      expect(c.mic.bannerSeen, isTrue);
      expect(c.mic.cue!.seen, isTrue);
      expect(c.tripInputs.entries.single.heard, CameraTexts.heard);
      expect(distanceMeters(c.limits.ownStart!, NorthDrive.at(728)), lessThan(15), reason: 'where the sign stands');
      a.elapse(const Duration(seconds: 9));
      expect(c.mic.banner, isNull);

      see(1100, sign(120));
      expect(c.limits.shownLimit, 120);
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(c.limits.shownLimit, 80);
      expect((c.mic.banner, c.mic.bannerSeen), ('Zurückgenommen: Tempo 120', false));
    });
  });

  test('the limit that holds already is not put in again, the camera sign tells it', () {
    drive((c, d, a, w, see) {
      c.limits.tapSign(80);
      final inputs = c.tripInputs.entries.length;
      d.to(660);
      seen = [sign(80)];
      d.to(700);
      seen = [];
      while (w.agrees == null && d.c.me!.latitude < NorthDrive.at(800).latitude) {
        d.to((d.c.me!.latitude - 50) * 111195 + 20);
        a.flushMicrotasks();
      }
      expect(w.agrees, (kmh: 80, sign: null));
      expect(c.tripInputs.entries, hasLength(inputs));
      expect(c.mic.banner, isNull);
      a.elapse(const Duration(seconds: 2));
      expect(w.agrees, isNull);
    });
  });

  test('"Alle Schilder anzeigen" also tells of a known sign, once, and never over what was put in', () {
    drive((c, d, a, w, see) {
      w.use(true, tellAll: true);
      see(700, sign(80));
      expect(c.mic.banner, 'Kamera: Tempo 80');
      expect(c.mic.bannerRead, isNull);
      a.elapse(const Duration(seconds: 40));

      see(1100, sign(80));
      expect(c.mic.banner, CameraTexts.known('Tempo 80'));
      expect((c.mic.bannerRead, c.mic.bannerKnown), ((kmh: 80, sign: null), (kmh: 80, sign: null)));
      expect((c.mic.bannerSeen, c.mic.bannerAsks), (false, null), reason: 'nothing to take back or to answer');
      a.elapse(const Duration(seconds: 5));
      expect(c.mic.banner, isNull);
      see(1300, sign(80));
      expect(c.mic.banner, isNull, reason: 'told a moment ago');

      a.elapse(const Duration(seconds: 40));
      see(1700, sign(120));
      c.mic.tellRead('x', (kmh: 80, sign: null), known: true);
      expect(c.mic.banner, 'Kamera: Tempo 120', reason: 'with its button');

      a.elapse(const Duration(seconds: 40));
      w.use(true);
      see(2100, sign(120));
      expect(c.mic.banner, isNull, reason: 'switched off');
    });
  });

  test('"Alle Schilder anzeigen" tells of a sign that is not put in', () {
    drive((c, d, a, w, see) {
      w.use(true, tellAll: true);
      see(700, sign(80, plate: (kind: PlateKind.lorries, value: 0)));
      expect(c.mic.banner, CameraTexts.notEntered('Tempo 80'));
      expect(c.mic.bannerKnown, isNull, reason: 'the head-up view would show it as if it held');
      expect(c.limits.shownLimit, isNot(80));
    });
  });

  test('another sign stands in the list and on the map with the game off, without points', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.noOvertaking));
      expect(c.mic.banner, 'Kamera: Überholverbot');
      final saved = c.game.signs.single;
      expect(saved.kind, SignKind.noOvertaking);
      expect(distanceMeters(saved.at, NorthDrive.at(728)), lessThan(15));
      expect(c.game.spotsNear(NorthDrive.at(650), 0), hasLength(1));
      expect(c.game.points, 0);
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(c.game.signs, isEmpty);
    });
  });

  test('the list leaves out a sign the camera put in when the car was beside it', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.roundabout));
      final sign = c.game.signs.single;
      expect(c.game.spotsNear(sign.at, 0), isEmpty);
      expect(c.game.spotsNear(NorthDrive.at(780), 0), isEmpty);
      expect(c.game.spotsNear(NorthDrive.at(600), 0), hasLength(1), reason: 'the next time it is ahead');
    });
  });

  test('a sign the driver says stays in the list for a while', () {
    drive((c, d, a, w, see) {
      d.to(700);
      c.game.add([SignKind.roundabout], NorthDrive.at(700), 0);
      a.flushMicrotasks();
      expect(c.game.spotsNear(NorthDrive.at(700), 0), hasLength(1));
      expect(c.game.spotsNear(NorthDrive.at(780), 0), hasLength(1));
      expect(c.game.spotsNear(NorthDrive.at(820), 0), isEmpty);
    });
  });

  test('with the game on the camera earns no points, and none are taken', () {
    drive(game: true, (c, d, a, w, see) {
      see(700, shape(SeenSign.stop));
      see(1000, sign(80));
      expect(c.game.signs, hasLength(1));
      expect(c.game.points, 0);
      c.mic.rejectSeen();
      c.game.takeBack(c.game.signs);
      a.flushMicrotasks();
      expect(c.game.points, 0);
    });
  });

  test('roadworks begin with their sign and end with the end of all bans', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.roadworks));
      expect(c.reports.openRoadworks, isNotNull);
      see(900, sign(60));
      expect(c.limits.shownLimit, 60);
      see(1100, shape(SeenSign.roadworks));
      expect(c.reports.all, hasLength(1));
      see(1300, shape(SeenSign.allEnd));
      expect(c.reports.openRoadworks, isNull);
      expect(c.limits.own.sign == 60, isFalse);
      expect(c.mic.banner, startsWith('Kamera: Ende aller'));
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(c.reports.openRoadworks, isNotNull);
      expect(c.limits.shownLimit, 60);
    });
  });

  test('roadworks the camera reads grow until it sees their end, then their length and limit are known', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.roadworks));
      see(900, sign(60));
      expect(c.reports.all.single.way, isEmpty);
      final soFar = lineLength(c.reports.driven(c.me));
      d.to(1500);
      expect(lineLength(c.reports.driven(c.me)), closeTo(soFar + 520, 30));
      see(1700, shape(SeenSign.allEnd));
      final r = c.reports.all.single;
      expect((r.open, r.kmh), (false, 60));
      expect(lineLength(r.way), closeTo(1000, 45));

      // The next day: they are known before their end is seen, also if it is missed.
      d.restart();
      see(700, shape(SeenSign.roadworks));
      final again = c.reports.openRoadworks!;
      expect((again.id, again.kmh), (r.id, 60));
      expect(lineLength(again.way), closeTo(1000, 45));
      c.reports.clear();
      expect(c.reports.all.single.end, r.way.last);
    });
  });

  test('a plate tells how long roadworks are: they end there, the limit goes on', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.roadworks));
      c.reports.lasts(600);
      see(900, sign(60));
      d.to(1200);
      expect(c.reports.openRoadworks, isNotNull);
      d.to(1400);
      final r = c.reports.all.single;
      expect((r.open, r.kmh), (false, 60));
      expect(lineLength(r.way), closeTo(600, 45));
      expect(c.limits.shownLimit, 60);
    });
  });

  test('the picture of a sign stays with its entry until "Falsch" or for 7 days, also after an answer', () {
    final cut = Uint8List(SignPictures.width * SignPictures.height * 4);
    drive(cut: cut, game: true, (c, d, a, w, see) {
      see(700, sign(80));
      see(900, shape(SeenSign.priorityRoad));
      see(1100, sign(60));
      List<bool> has() => [for (final e in c.tripInputs.entries) e.picture != null];
      expect(has(), [true, true, true]);
      final first = c.tripInputs.entries.first;
      expect((first.photo != null, first.reading!.what.kmh), (true, 80));
      expect((first.box!.x, first.box!.y), (.5, .5), reason: 'where the sign is in the photo');
      c.mic.rejectSeen();
      a.flushMicrotasks();
      expect(has(), [true, true, false], reason: '"Falsch"');
      final review = TripReview(c);
      review.confirm(review.items().first);
      expect(has().take(2), [true, true], reason: 'answered');
      d.now = d.now.add(const Duration(days: 7));
      c.tripInputs.add(TripKind.unclear, NorthDrive.at(0), 0);
      expect(has().any((x) => x), isFalse, reason: 'too old');
    });
  });

  test('what the driver added below a sign counts the next time the camera sees it', () {
    drive((c, d, a, w, see) {
      see(700, sign(80));
      expect(c.limits.shownLimit, 80);
      final review = TripReview(c);
      review.complete(review.items().single, const SignExtra(lorries: true));
      a.flushMicrotasks();
      expect(c.limits.shownLimit, isNull);
      d.restart();
      see(700, sign(80));
      expect(c.limits.shownLimit, isNull, reason: 'for lorries only');
      expect(c.tripInputs.entries, hasLength(1));
    });
  });

  test('an arrow the driver added: the next time Navi asks whether it is for those who turn off', () {
    drive((c, d, a, w, see) {
      see(700, sign(80));
      final review = TripReview(c);
      review.complete(review.items().single, const SignExtra(arrow: SignArrow.right));
      a.flushMicrotasks();
      d.restart();
      see(700, sign(80));
      expect(c.limits.shownLimit, isNull);
      expect(c.mic.bannerAsks, (kmh: 80, sign: null));
    });
  });

  test('the end of a limit lifts it', () {
    drive((c, d, a, w, see) {
      see(700, sign(80));
      see(1000, shape(SeenSign.limitEnd));
      expect(c.limits.own.sign, anyOf(isNull, liftSign));
      expect(c.limits.shownLimit, isNull);
    });
  });

  test('a sign of another road is not put in', () {
    drive((c, d, a, w, see) {
      see(700, shape(SeenSign.noEntry, x: 60));
      see(1000, shape(SeenSign.giveWay, x: 20));
      expect(c.game.signs, isEmpty);
      expect(c.tripInputs.entries, isEmpty);
      expect(c.mic.banner, isNull);
      see(1300, shape(SeenSign.giveWay, x: 260));
      expect(c.game.signs.single.kind, SignKind.giveWay);
    });
  });

  group('with a plate below', () {
    SignPlate plate(PlateKind kind, [int value = 0]) => (kind: kind, value: value);

    test('"2 km" with arrows: the limit ends there', () {
      drive((c, d, a, w, see) {
        see(700, sign(80, plate: plate(PlateKind.length, 1000)));
        expect(c.mic.banner, 'Kamera: Tempo 80 für 1 km');
        expect(c.limits.shownLimit, 80);
        d.to(1600);
        expect(c.limits.shownLimit, 80);
        d.to(1900);
        expect(c.limits.shownLimit, isNull);
      });
    });

    test('hours: the limit holds only then', () {
      drive((c, d, a, w, see) {
        see(700, sign(80, plate: plate(PlateKind.hours, 2206))); // it is noon
        expect(c.mic.banner, 'Kamera: Tempo 80, 22–6 Uhr');
        expect(c.limits.shownLimit, isNull);
        expect(c.tripInputs.entries, hasLength(1));
      });
    });

    test('"in 1 km": the limit begins there', () {
      drive((c, d, a, w, see) {
        see(700, sign(80, plate: plate(PlateKind.distance, 1000)));
        expect(c.mic.banner, 'Kamera: Tempo 80 in 1 km');
        expect(c.limits.shownLimit, isNull);
        d.to(1900);
        a.flushMicrotasks();
        expect(c.limits.shownLimit, 80);
      });
    });

    test('when wet: only asked about', () {
      drive((c, d, a, w, see) {
        see(700, sign(80, plate: plate(PlateKind.wet)));
        expect(c.limits.shownLimit, isNull);
        expect(c.mic.bannerAsks, (kmh: 80, sign: null));
        expect(c.mic.banner, contains('Nässe'));
        c.mic.acceptSeen();
        a.flushMicrotasks();
        expect(c.limits.shownLimit, 80);
      });
    });

    test('for lorries only: nothing', () {
      drive((c, d, a, w, see) {
        see(700, sign(60, plate: plate(PlateKind.lorries)));
        see(1000, shape(SeenSign.noOvertaking, plate: plate(PlateKind.lorries)));
        expect(c.tripInputs.entries, isEmpty);
        expect(c.mic.banner, isNull);
      });
    });
  });

  test('a sticker on the lorry ahead is not put in', () {
    drive((c, d, a, w, see) {
      seen = [sign(80)];
      d.to(1000);
      seen = [];
      d.to(1100);
      expect(c.limits.shownLimit, isNull);
      expect(c.mic.banner, anyOf(isNull, CameraTexts.aimLater), reason: 'this phone has no motion sensors');
    });
  });

  test('the same sign on both sides of the road goes in once', () {
    drive((c, d, a, w, see) {
      d.to(660);
      seen = [shape(SeenSign.allEnd, x: 60), shape(SeenSign.allEnd, x: 700)];
      d.to(700);
      seen = [];
      d.to(780);
      a.flushMicrotasks();
      expect(c.game.signs, hasLength(1));
      expect(c.tripInputs.entries.where((e) => e.kind == TripKind.sign), hasLength(1));
    });
  });

  group('beside an exit', () {
    Map<String, Object> way(int id, String kind, List<(double, double)> line) => {
      'type': 'way',
      'id': id,
      'nodes': [for (var i = 0; i < line.length; i++) id * 10 + i],
      'geometry': [
        for (final (north, east) in line) {'lat': 50 + north / 111195, 'lon': 10 + east / 71475},
      ],
      'tags': {'highway': kind, 'maxspeed': kind == 'motorway' ? '120' : '60', 'oneway': 'yes'},
    };
    final roads = OverpassService(
      client: MockClient(
        (_) async => jsonResponse({
          'elements': [
            way(1, 'motorway', [(-500, 0), (3000, 0)]),
            way(2, 'motorway_link', [(700, 0), (800, 15), (900, 60)]),
          ],
        }),
      ),
    );

    test('a sign on the right is only asked about, "Ja" puts it in', () {
      drive(roads: roads, (c, d, a, w, see) {
        final before = c.limits.shownLimit;
        see(720, sign(70, x: 260));
        expect(c.mic.bannerAsks, (kmh: 70, sign: null));
        expect(c.limits.shownLimit, before);
        expect(c.tripInputs.entries, isEmpty);
        c.mic.acceptSeen();
        a.flushMicrotasks();
        expect(c.limits.shownLimit, 70);
      });
    });

    test('without an answer nothing is put in', () {
      drive(roads: roads, (c, d, a, w, see) {
        see(720, sign(70, x: 260));
        a.elapse(const Duration(seconds: 20));
        expect(c.mic.banner, isNull);
        expect(c.tripInputs.entries, isEmpty);
        expect(c.limits.shownLimit, isNot(70));
      });
    });

    test('without an answer it is asked again after the drive', () {
      drive(roads: roads, (c, d, a, w, see) {
        see(720, sign(70, x: 260));
        d.to(1600);
        final asked = c.tripInputs.entries.single;
        expect((asked.kind, asked.sign, asked.heard), (TripKind.asked, 70, CameraTexts.heard));
        expect(distanceMeters(asked.at, NorthDrive.at(748)), lessThan(30));
        expect(d.now.difference(asked.when).inSeconds, greaterThan(20), reason: 'when it was seen');
        expect(c.limits.shownLimit, isNot(70));

        final review = TripReview(c), item = review.items().single;
        review.no(item);
        expect((review.open, c.limits.savedTrails.where((t) => t.kmh == 70).length), (0, 0));
        review.yes(item);
        expect(c.limits.savedTrails.where((t) => t.kmh == 70), hasLength(1));
        expect(review.items().single.what, const TripWhat.limit(70));
      });
    });

    test('answered on the road, or with hours below it, it is not asked again', () {
      drive(roads: roads, (c, d, a, w, see) {
        see(720, sign(70, x: 260));
        c.mic.acceptSeen();
        d.to(1600);
        expect(c.tripInputs.entries.where((e) => e.kind == TripKind.asked), isEmpty);
      });
      drive(roads: roads, (c, d, a, w, see) {
        see(720, sign(70, x: 260, plate: (kind: PlateKind.hours, value: 2206)));
        d.to(1600);
        expect(c.tripInputs.entries, isEmpty);
      });
    });

    test('the end of the drive does not lose the question', () {
      drive(roads: roads, (c, d, a, w, see) {
        see(720, sign(70, x: 260));
        w.use(false);
        expect(c.tripInputs.entries.single.kind, TripKind.asked);
      });
    });

    group('on the way up to a motorway', () {
      Map<String, Object> part(int id, String kind, int kmh, double from, double to) =>
          way(id, kind, [(from, 0), (to, 0)])..['tags'] = {'highway': kind, 'maxspeed': '$kmh', 'oneway': 'yes'};
      final ramp = OverpassService(
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [
              part(1, 'secondary', 70, -500, 1000),
              part(2, 'motorway_link', 70, 1000, 1400),
              part(3, 'motorway', 120, 1400, 4000),
            ],
          }),
        ),
      );

      test('70, 50 and 30 on the left count without a question, the last one up to the motorway', () {
        drive(roads: ramp, (c, d, a, w, see) {
          for (final (i, kmh) in [70, 50, 30].indexed) {
            see(600 + i * 120, sign(kmh, x: 60));
            expect((c.mic.bannerAsks, c.limits.shownLimit), (null, kmh));
          }
          d.to(1340);
          expect(c.limits.shownLimit, 30, reason: 'on the ramp');
          d.to(1600);
          expect(c.limits.shownLimit, 120);
        });
      });

      test('a limit the sign below announces ends with the ramp as well', () {
        drive(roads: ramp, (c, d, a, w, see) {
          see(700, sign(30, x: 60, plate: (kind: PlateKind.distance, value: 200)));
          d.to(1100);
          expect(c.limits.shownLimit, 30);
          d.to(1600);
          expect(c.limits.shownLimit, 120);
        });
      });
    });

    test('the car that takes the exit gets the limit without an answer', () {
      final straight = OverpassService(
        client: MockClient(
          (_) async => jsonResponse({
            'elements': [
              way(1, 'motorway', [(-500, 0), (700, 0), (800, -15), (900, -60), (1500, -400)]),
              way(2, 'motorway_link', [(700, 0), (3000, 0)]),
            ],
          }),
        ),
      );
      drive(roads: straight, (c, d, a, w, see) {
        see(720, sign(70, x: 260));
        d.to(1000);
        a.flushMicrotasks();
        expect(c.limits.shownLimit, 70);
        expect(c.tripInputs.entries, hasLength(1));
      });
    });

    test('on the left, on both sides and far from the exit it goes in at once', () {
      drive(roads: roads, (c, d, a, w, see) {
        see(720, sign(70, x: 60));
        expect(c.limits.shownLimit, 70);
        see(1300, sign(80, x: 260));
        expect(c.limits.shownLimit, 80);
      });
      drive(roads: roads, (c, d, a, w, see) {
        d.to(680);
        seen = [sign(70, x: 20), sign(70, x: 300)];
        d.to(720);
        seen = [];
        d.to(800);
        a.flushMicrotasks();
        expect(c.limits.shownLimit, 70);
      });
    });
  });

  test('aligned standing, nothing is put in', () {
    drive((c, d, a, w, see) {
      d.park();
      w.align(true);
      seen = [sign(70)];
      a.elapse(const Duration(seconds: 3));
      seen = [];
      a.elapse(const Duration(seconds: 3));
      expect(c.limits.shownLimit, isNull);
      expect(c.tripInputs.entries, isEmpty);
      w.align(false);
    });
  });

  test('every sign the camera knows has a name and an input', () {
    for (final s in SeenSign.values) {
      expect(seenName((kmh: null, sign: s)), isNotEmpty, reason: s.name);
      expect(commandsFor((kmh: null, sign: s), inRoadworks: false), isNotEmpty, reason: s.name);
    }
    expect(commandsFor((kmh: 70, sign: null), inRoadworks: false), [const SetLimit(70)]);
    final limits = signLimits.map((k) => seenName((kmh: k, sign: null)));
    expect(limits.first, 'Tempo 10');
  });
}
