import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/drive_actions.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/plate_memory.dart';
import 'package:navi/logic/sign_extra.dart';
import 'package:navi/logic/sign_reading.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/logic/time_window.dart';
import 'package:navi/logic/trip_extras.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/logic/trip_line.dart';
import 'package:navi/logic/trip_moves.dart';
import 'package:navi/logic/trip_review.dart';
import 'package:navi/logic/trip_way.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/sign_reader/sign_plate.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/north_drive.dart';

const _seventy = (kmh: 70, sign: null);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an entry with all it can hold is the same after a restart', () {
    final e = TripEntry(
      id: 3,
      kind: TripKind.aside,
      at: NorthDrive.at(0),
      when: DateTime(2026, 5, 4),
      checked: true,
      picture: 'a',
      photo: 'b',
      box: (x: .25, y: .5, r: .0125),
      reading: const SignReading(_seventy, plate: (kind: PlateKind.length, value: 2000), unread: true),
      extra: const SignExtra(
        second: TripWhat.sign(SignKind.noOvertaking),
        hours: TimeWindow(22 * 60, 6 * 60),
        length: 500,
        begins: 200,
        arrow: SignArrow.right,
        wet: true,
        lorries: true,
      ),
      shows: const TripWhat.limit(70),
      way: [NorthDrive.at(-90), NorthDrive.at(30)],
    );
    final again = TripEntry.decode(e.encode())!;
    expect(again.encode(), e.encode());
    expect((again.box, again.extra!.hours, again.shows), (e.box, e.extra!.hours, e.shows));
    expect(distanceMeters(again.way.first, e.way.first), lessThan(.2));
    expect(
      extraLine(again.extra, second: 'Überholverbot'),
      'Zweites Schild: Überholverbot · Gilt für 500 m · Beginnt in 200 m · 22–6 Uhr · Pfeil rechts · Bei Nässe · Nur Lkw',
    );
    expect(extraLine(const SignExtra()), isNull);
  });

  test('what was read is where the driver goes on from', () {
    SignExtra of(PlateKind kind, [int value = 0]) =>
        SignExtra.of(SignReading(_seventy, plate: (kind: kind, value: value)));
    expect(of(PlateKind.length, 800).length, 800);
    expect(of(PlateKind.distance, 200).begins, 200);
    expect(of(PlateKind.hours, 2206).hours, const TimeWindow(22 * 60, 6 * 60));
    expect(of(PlateKind.wet).wet, isTrue);
    expect(of(PlateKind.left).arrow, SignArrow.left);
    expect(of(PlateKind.other).isEmpty, isTrue);
  });

  test('two looks at a plate that nobody can read make it unread, one that is read does not', () {
    PlateVotes votes(PlateKind kind) => PlateVotes()
      ..add((kind: kind, value: 0), .95, 80)
      ..add((kind: kind, value: 0), .95, 80);
    expect(votes(PlateKind.other).unread, isTrue);
    expect(votes(PlateKind.none).unread, isFalse);
    expect(votes(PlateKind.wet).unread, isFalse);
    expect(PlateVotes().unread, isFalse);
  });

  test('the way goes from 90 m before to 30 m behind the place, and only grows that far', () {
    northDrive((c, d, a) {
      DriveActions(c).setLimit(70);
      final place = c.me!;
      d.to(600);
      a.flushMicrotasks();
      final way = c.tripInputs.entries.single.way;
      expect(distanceMeters(way.first, place), inInclusiveRange(70, 90));
      expect(distanceMeters(way.last, place), inInclusiveRange(30, 50));
      expect(way.first.latitude < place.latitude && place.latitude < way.last.latitude, isTrue);

      final arrows = wayArrows(way, 37);
      expect([for (final x in arrows) x.tip], [for (var i = 1; i < arrows.length; i++) false, true]);
      expect(arrows.length, inInclusiveRange(3, 5));
      for (final x in arrows) {
        expect(angleBetween(x.bearing, 0), lessThan(2), reason: 'it drove north');
      }
    });
  });

  test('without a way a straight line in the direction driven, without that none', () {
    TripItem item(double? bearing) => TripItem(
      TripEntry(id: 0, kind: TripKind.limit, at: NorthDrive.at(0), when: DateTime(2026), bearing: bearing),
      const TripWhat.limit(70),
      NorthDrive.at(0),
    );
    expect(distanceMeters(drivenWay(item(0)).first, NorthDrive.at(-90)), lessThan(2));
    expect(distanceMeters(drivenWay(item(0)).last, NorthDrive.at(30)), lessThan(2));
    expect(drivenWay(item(null)), isEmpty);
    expect(wayArrows(const [], 37), isEmpty);
  });

  test('a limit gets hours, length and a later start, and holds so on the next drive', () {
    northDrive((c, d, a) {
      final actions = DriveActions(c)..setLimit(70);
      final place = c.me!;
      d.to(900);
      actions.setLimit(100);
      d.to(1200);
      final r = TripReview(c);
      r.complete(
        r.items().first,
        const SignExtra(
          hours: TimeWindow(6 * 60, 22 * 60),
          length: 300,
          begins: 100,
          second: TripWhat.sign(SignKind.children),
        ),
      );
      a.flushMicrotasks();
      final t = c.limits.savedTrails.firstWhere((t) => t.sign == 70);
      expect((t.window, t.length), (const TimeWindow(6 * 60, 22 * 60), 300));
      expect(distanceMeters(t.from!, place), closeTo(100, 3));
      expect(c.game.signs.single.kind, SignKind.children);
      final items = r.items();
      expect(items.where((i) => i.checked).map((i) => i.what), [
        const TripWhat.limit(70),
        const TripWhat.sign(SignKind.children),
      ]);
      expect(distanceMeters(items.first.at, place), lessThan(1), reason: 'the sign itself stays where it stands');
      // Said again the same way, nothing moves on and no third sign comes.
      r.complete(items.first, items.first.entry.extra!);
      final after = c.limits.savedTrails.firstWhere((t) => t.sign == 70);
      expect(distanceMeters(after.from!, place), closeTo(100, 3));
      expect(c.game.signs, hasLength(1));
      // Moved, the plate goes with it; taken back, the limit begins at the sign again.
      r.move(r.items().first, pointAhead(place, 0, 20));
      final moved = c.limits.savedTrails.firstWhere((t) => t.sign == 70);
      expect((moved.length, distanceMeters(moved.from!, place).round()), (300, 120));
      r.complete(r.items().first, const SignExtra());
      final plain = c.limits.savedTrails.firstWhere((t) => t.sign == 70);
      expect((plain.length, plain.window, distanceMeters(plain.from!, place).round()), (null, null, 20));
    });
  });

  test('a sign keeps length and start', () {
    northDrive((c, d, a) {
      c.game.add([SignKind.children], c.me!, 0);
      a.flushMicrotasks();
      final r = TripReview(c);
      r.complete(r.items().single, const SignExtra(length: 400, begins: 200));
      expect((c.game.signs.single.length, c.game.signs.single.begins), (400, 200));
      expect(r.items().single.checked, isTrue);
    });
  });

  for (final (extra, plate) in const [
    (SignExtra(arrow: SignArrow.left), PlateKind.left),
    (SignExtra(lorries: true), PlateKind.lorries),
    (SignExtra(wet: true), PlateKind.wet),
  ]) {
    test('${plate.name}: the limit goes, and the camera knows it the next time, also after a restart', () {
      northDrive((c, d, a) {
        DriveActions(c).setLimit(70);
        final place = c.me!;
        d.to(700);
        final r = TripReview(c);
        r.complete(r.items().single, extra);
        a.flushMicrotasks();
        expect(c.limits.shownLimit, isNot(70));
        expect(r.items().single.entry.kind, TripKind.aside);
        expect(r.items().single.what, const TripWhat.limit(70));
        final again = PlateMemory(StorageService());
        a.flushMicrotasks();
        expect(again.at(const TripWhat.limit(70), place, 0)?.kind, plate);
        expect(again.at(const TripWhat.limit(70), place, 180), isNull, reason: 'the other way');
        expect(again.at(const TripWhat.limit(60), place, 0), isNull);

        // It was for this road after all.
        r.complete(r.items().single, const SignExtra());
        a.flushMicrotasks();
        expect(r.items().single.entry.kind, TripKind.limit);
        expect(c.limits.savedTrails.any((t) => t.sign == 70), isTrue);
        expect(c.tripInputs.plates.at(const TripWhat.limit(70), place, 0), isNull);
      });
    });
  }

  test('a plate that was not read is no case for "Alle stimmen", until something is added', () {
    northDrive((c, d, a) {
      c.tripInputs.heardFrom(
        'x',
        () => DriveActions(c).setLimit(70),
        picture: (cut: Uint8List(0), photo: null, box: null, reading: const SignReading(_seventy, unread: true)),
      );
      a.flushMicrotasks();
      final r = TripReview(c);
      r.confirmAll();
      expect((r.open, r.items().single.entry.plateUnread), (1, true));
      r.complete(r.items().single, const SignExtra());
      expect((r.open, r.items().single.entry.plateUnread), (0, false));
    });
  });

  test('what was answered goes 7 days after the drive', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 5, 4);
    final i = TripInputs(storage: StorageService(), now: () => now);
    await i.loaded;
    i.add(TripKind.unclear, NorthDrive.at(0), 0);
    i.add(TripKind.unclear, NorthDrive.at(0), 0);
    i.put(i.entries.first.copyWith(checked: true));
    now = now.add(const Duration(days: 6, hours: 23));
    i.dropOld();
    expect(i.entries, hasLength(2));
    now = now.add(const Duration(hours: 1));
    i.dropOld();
    expect(i.entries.single.checked, isFalse, reason: 'a question stays until it is answered');
    i.dispose();
  });
}
