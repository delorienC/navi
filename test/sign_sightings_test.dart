import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_notes.dart';
import 'package:navi/logic/sign_sightings.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'support/sign_looks.dart';

void main() {
  final start = DateTime(2026);

  /// Feeds pictures 150 ms apart; gives what was noticed and read, by picture.
  ({List<int> noticed, List<(int, int)> read}) see(List<List<RingLook>> pictures) {
    final s = SignSightings(), noticed = <int>[], read = <(int, int)>[];
    for (final (i, looks) in pictures.indexed) {
      final got = s.add(looks, start.add(Duration(milliseconds: 150 * i)));
      noticed.addAll(got.noticed.map((_) => i));
      read.addAll(got.read.map((r) => (i, r.kmh!)));
    }
    return (noticed: noticed, read: read);
  }

  final nothing = List.filled(10, const <RingLook>[]);

  test('two sure pictures are enough, one is not yet', () {
    final got = see([
      [sign(50)],
      [sign(50, x: 180)],
      [sign(50, x: 210)],
    ]);
    expect(got.noticed, [1]);
    expect(got.read, [(1, 50)]);
  });

  test('a single clear and large picture is told when the sign is gone, others never', () {
    expect(
      see([
        [sign(120, sure: .99)],
        ...nothing,
      ]).read,
      [(7, 120)],
    );
    expect(
      see([
        [sign(120, sure: .9)],
        ...nothing,
      ]).read,
      isEmpty,
    );
    expect(
      see([
        [sign(120, sure: .99, px: 24)],
        ...nothing,
      ]).read,
      isEmpty,
    );
    expect(
      see([
        [sign(120, sure: .99)],
        ...nothing,
      ]).noticed,
      isEmpty,
    );
  });

  test('poor pictures add up, in the end after the sign is gone', () {
    expect(
      see([
        for (var i = 0; i < 5; i++) [sign(70, sure: .6)],
      ]).read,
      [(3, 70)],
    );
    expect(
      see([
        [sign(70, sure: .75)],
        [sign(70, sure: .75)],
        ...nothing,
      ]).read,
      [(8, 70)],
    );
    expect(
      see([
        [sign(70, sure: .5)],
        [sign(70, sure: .5)],
        ...nothing,
      ]).read,
      isEmpty,
    );
  });

  test('pictures that contradict each other are no limit', () {
    final got = see([
      [sign(60, sure: .8)],
      [sign(80, sure: .8)],
      [sign(60, sure: .6)],
      [sign(80, sure: .8)],
      ...nothing,
    ]);
    expect(got.noticed, [1]);
    expect(got.read, isEmpty);
  });

  test('two signs at once are kept apart, a truck with a sticker does not hide a sign', () {
    final got = see([
      for (var i = 0; i < 20; i++) [sign(80, x: 100, px: 24), if (i >= 10) sign(120, x: 400.0 + i * 10, px: 40.0 + i)],
    ]);
    expect(got.read, [(1, 80), (11, 120)]);
  });

  test('something that is no limit is not even noticed', () {
    final got = see(List.filled(8, [other()]));
    expect(got.noticed.length + got.read.length, 0);
  });

  group('the card', () {
    void card(void Function(CameraNotes n, FakeAsync a, SignSighting Function(int? kmh, {LatLng? at}) make) body) {
      fakeAsync((a) {
        final n = CameraNotes(() {}, () => a.getClock(start).now());
        body(
          n,
          a,
          (kmh, {at}) => SignSighting(sign(kmh ?? 50), start, at)
            ..kmh = kmh
            ..past = at != null,
        );
        n.clear();
      });
    }

    const second = Duration(seconds: 1);

    test('"noticed" stays at least 1.5 seconds, then the limit takes its place for four', () {
      card((n, a, make) {
        final s = make(null);
        n.noticed(s);
        expect(n.note, (kmh: null, behind: null));
        s.kmh = 50;
        expect(n.read(s, () => null), isTrue);
        a.elapse(second);
        expect(n.note?.kmh, isNull);
        a.elapse(second);
        expect(n.note?.kmh, 50);
        a.elapse(second * 3);
        expect(n.note, isNotNull);
        a.elapse(second);
        expect(n.note, isNull);
      });
    });

    test('a sign that is not read goes away without a word, after eight seconds at the latest', () {
      card((n, a, make) {
        final s = make(null);
        n.noticed(s);
        n.inView([s]);
        a.elapse(second * 2);
        expect(n.note, isNotNull);
        n.inView([]);
        expect(n.note, isNull);
        a.elapse(second * 9);
        n.noticed(s);
        a.elapse(second * 7);
        expect(n.note, isNotNull);
        a.elapse(second);
        expect(n.note, isNull);
      });
    });

    test('only one "noticed" in ten seconds, and it never takes a limit away', () {
      card((n, a, make) {
        n.noticed(make(null));
        a.elapse(second * 9);
        n.noticed(make(null));
        expect(n.note, isNull);
        n.read(make(70), () => null);
        a.elapse(second * 2);
        n.noticed(make(null));
        expect(n.note?.kmh, 70);
      });
    });

    test('how far behind the sign is, in steps of ten metres and not when it is near', () {
      card((n, a, make) {
        const here = LatLng(50, 10);
        n.read(make(80, at: here), () => const LatLng(50.00108, 10));
        expect(n.note, (kmh: 80, behind: 120));
        n.read(make(60, at: here), () => const LatLng(50.0001, 10));
        expect(n.note, (kmh: 60, behind: null));
      });
    });

    test('the same limit again after 30 seconds, or on a new drive', () {
      card((n, a, make) {
        expect(n.read(make(80), () => null), isTrue);
        a.elapse(second * 29);
        expect(n.read(make(80), () => null), isFalse);
        a.elapse(second);
        expect(n.read(make(80), () => null), isTrue);
        n.clear(forget: true);
        expect(n.read(make(80), () => null), isTrue);
      });
    });
  });
}
