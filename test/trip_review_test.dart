import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/limit_actions.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/logic/trip_moves.dart';
import 'package:navi/logic/trip_review.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/own_trail.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/road_class.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_speech.dart';
import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10);

/// A free drive northwards with the game mode on; [body] gets the controller,
/// the review and a way to drive on.
void _drive(void Function(NaviController c, TripReview r, void Function(double m) to, FakeAsync a) body) {
  SharedPreferences.setMockInitialValues({});
  fakeAsync((async) {
    var now = DateTime(2026, 5, 4, 12);
    final c = NaviController(
      location: TestLocation(),
      geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
      storage: StorageService(),
      voice: TestVoice(),
      speech: FakeSpeech(),
      keepAwake: TestKeepAwake(),
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []}))),
      now: () => now,
    );
    var at = 0.0;
    void to(double m) {
      while (at < m) {
        at += 20;
        now = now.add(const Duration(seconds: 1));
        c.applyPosition(_at(at), speed: 20, accuracy: 5, heading: 0, time: now);
        async.elapse(const Duration(seconds: 1));
      }
    }

    c.game.setOn(true);
    async.flushMicrotasks();
    to(400);
    body(c, TripReview(c), to, async);
    c.dispose();
    async.flushTimers();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every input of a drive waits to be checked, also after a restart', () {
    _drive((c, r, to, async) {
      final actions = DriveActions(c);
      c.game.add([SignKind.values.first], c.me!, 0);
      async.flushMicrotasks();
      to(600);
      actions.setLimit(70);
      to(900);
      actions.startTown();
      to(1200);
      actions.startRoadworks(null);
      c.tripInputs.unclear('tempo zehn', c.me!, 0, c.tripInputs.clock);
      async.flushMicrotasks();

      expect(r.items().map((i) => i.what), [
        TripWhat.sign(SignKind.values.first),
        const TripWhat.limit(70),
        const TripWhat.town(start: true),
        const TripWhat.works(),
        const TripWhat.unclear(),
      ]);
      expect(r.open, 5);

      final again = TripInputs(storage: StorageService());
      async.flushMicrotasks();
      expect(again.entries.map((e) => e.kind), c.tripInputs.entries.map((e) => e.kind));
      again.dispose();
    });
  });

  test('a finished drive asks, "Alles stimmt" leaves only the unclear', () {
    _drive((c, r, to, async) {
      DriveActions(c).setLimit(70);
      c.tripInputs.unclear('tempo', c.me!, 0, c.tripInputs.clock);
      expect(c.tripInputs.asking, isFalse);
      c.game.endTrip();
      expect(c.tripInputs.asking, isTrue);
      r.confirmAll();
      expect(r.open, 1);
      expect(r.any, isTrue, reason: 'the answered one stays to be looked at');
      expect(r.items().where((i) => !i.checked).single.what, const TripWhat.unclear());
    });
  });

  test('delete takes the sign and its point, and can be taken back', () {
    _drive((c, r, to, async) {
      c.game.add([SignKind.values.first], c.me!, 0);
      async.flushMicrotasks();
      expect(c.game.points, 1);
      final undo = r.delete(r.items().single);
      expect((c.game.signs.length, c.game.points, r.items().length), (0, 0, 0));
      undo();
      expect((c.game.signs.length, c.game.points, r.items().length), (1, 1, 1));
    });
  });

  test('delete of a limit forgets its stretch on the device', () {
    _drive((c, r, to, async) {
      LimitActions(c).setLimit(70, toggle: false);
      to(700);
      LimitActions(c).setLimit(100, toggle: false);
      to(900);
      r.delete(r.items().first);
      async.flushMicrotasks();
      List<OwnTrail>? saved;
      StorageService().ownTrails().then((t) => saved = t);
      async.flushMicrotasks();
      expect(saved!.where((t) => t.kmh == 70), isEmpty);
    });
  });

  test('moving a sign and the start of a limit changes the real data', () {
    _drive((c, r, to, async) {
      c.game.add([SignKind.values.first], c.me!, 0);
      async.flushMicrotasks();
      r.move(r.items().single, _at(350));
      expect(distanceMeters(c.game.signs.single.at, _at(350)), lessThan(1));
      r.delete(r.items().single);

      LimitActions(c).setLimit(70, toggle: false);
      to(700);
      LimitActions(c).setLimit(100, toggle: false);
      r.move(r.items().first, _at(500));
      async.flushMicrotasks();
      final t = c.limits.savedTrails.singleWhere((t) => t.kmh == 70);
      expect(distanceMeters(t.from!, _at(500)), lessThan(1));
      expect(distanceMeters(r.items().first.at, _at(500)), lessThan(1));
    });
  });

  test('a town border moves and goes', () {
    _drive((c, r, to, async) {
      DriveActions(c).startTown();
      to(800);
      r.move(r.items().single, _at(450));
      async.flushMicrotasks();
      expect(distanceMeters(c.limits.townGates.single.at, _at(450)), lessThan(1));
      r.delete(r.items().single);
      async.flushMicrotasks();
      expect(c.limits.townGates, isEmpty);
    });
  });

  test('roadworks move and go', () {
    _drive((c, r, to, async) {
      DriveActions(c).startRoadworks(null);
      r.move(r.items().single, _at(500));
      expect(distanceMeters(c.reports.all.single.position, _at(500)), lessThan(1));
      r.delete(r.items().single);
      expect(c.reports.all, isEmpty);
    });
  });

  test('"Falsch verstanden": another number, another kind, the point stays', () {
    _drive((c, r, to, async) {
      LimitActions(c).setLimit(70, toggle: false);
      to(700);
      LimitActions(c).setLimit(100, toggle: false);
      r.change(r.items().first, const TripWhat.limit(30));
      async.flushMicrotasks();
      expect(c.limits.savedTrails.map((t) => t.kmh), [30]);
      expect((r.items().first.what, r.items().first.checked), (const TripWhat.limit(30), true));

      c.game.add([SignKind.values.first], c.me!, 0);
      async.flushMicrotasks();
      final points = c.game.points;
      r.change(r.items().last, TripWhat.sign(SignKind.values[1]));
      expect((c.game.signs.single.kind, c.game.points), (SignKind.values[1], points));
      r.change(r.items().last, const TripWhat.works());
      expect((c.game.signs.length, c.reports.all.length, c.game.points), (0, 1, points));
    });
  });

  test('something unclear gets a sign and its point', () {
    _drive((c, r, to, async) {
      c.tripInputs.unclear('am pel', c.me!, 0, c.tripInputs.clock);
      r.change(r.items().single, const TripWhat.sign(SignKind.stop));
      expect((c.game.signs.single.kind, c.game.points), (SignKind.stop, 1));
      expect(r.items().single.checked, isTrue);
    });
  });

  test('spoken, tapped or by itself is kept; old stored entries stay readable', () {
    _drive((c, r, to, async) {
      c.mic.enable();
      async.flushMicrotasks();
      c.mic.handle('Stoppschild');
      async.flushMicrotasks();
      to(600);
      c.tripInputs.tappedIn(() => LimitActions(c).setLimit(70, toggle: false));
      to(900);
      LimitActions(c).setLimit(100, toggle: false);
      expect(c.tripInputs.entries.map((e) => (e.heard, e.tapped)), [
        ('Stoppschild', false),
        (null, true),
        (null, false),
      ]);
      final spoken = TripEntry.decode(c.tripInputs.entries.first.encode())!;
      expect(spoken.heard, 'Stoppschild');
      expect(TripEntry.decode(c.tripInputs.entries[1].encode())!.tapped, isTrue);
      final old = TripEntry.decode('{"id":1,"kind":"sign","lat":50.0,"lon":10.0,"t":0,"ref":"3"}')!;
      expect((old.heard, old.tapped, old.ref), (null, false, '3'));
    });
  });

  test('a moved start cuts the way or lengthens it backwards', () {
    OwnTrail trail() => OwnTrail(
      sign: 70,
      kmh: 70,
      roadClass: RoadClass.rural,
      from: _at(0),
      to: _at(100),
      startedAt: DateTime(2026),
      endedAt: DateTime(2026),
      path: [_at(0), _at(40), _at(80)],
    );
    expect(movedStart(trail(), _at(50)).path, [_at(50), _at(80)]);
    expect(movedStart(trail(), _at(-30)).path, [_at(-30), _at(0), _at(40), _at(80)]);
  });

  test('roadworks not confirmed for four weeks are asked about, never deleted alone', () {
    SharedPreferences.setMockInitialValues({});
    fakeAsync((async) {
      var now = DateTime(2026, 5, 4, 12);
      final c = NaviController(
        location: TestLocation(),
        storage: StorageService(),
        voice: TestVoice(),
        speech: FakeSpeech(),
        keepAwake: TestKeepAwake(),
        now: () => now,
      );
      final r = TripReview(c);
      async.flushMicrotasks();
      c.reports.add(ReportKind.roadworks, _at(0), kmh: 50, bearing: 0);
      c.reports.endRoadworks(_at(300));
      now = now.add(const Duration(days: 27));
      expect(r.items(), isEmpty);
      now = now.add(const Duration(days: 8));
      expect(r.open, 1);
      final item = r.items().single;
      expect(item.weeks, 5);

      r.confirmAll(); // "all right" is for the inputs of the drive
      expect(r.open, 1);

      r.confirm(item);
      expect(r.open, 0);
      expect(r.again(item)!.checked, isTrue);
      expect(c.reports.all.single.end, isNotNull);
      now = now.add(const Duration(days: 28));
      expect(r.open, 1);

      final undo = r.delete(r.items().single);
      expect(c.reports.all, isEmpty);
      undo();
      expect(c.reports.all, hasLength(1));
      expect(c.tripInputs.entries, isEmpty);
      c.dispose();
      async.flushTimers();
    });
  });
}
