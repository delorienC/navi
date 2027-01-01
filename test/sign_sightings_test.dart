import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/camera_notes.dart';
import 'package:navi/logic/sign_sightings.dart';
import 'package:navi/services/sign_reader/seen_sign.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

import 'support/sign_looks.dart';

void main() {
  final start = DateTime(2026);

  /// Feeds pictures 150 ms apart; gives what was noticed and read, by picture.
  ({List<int> noticed, List<(int, int)> read}) see(List<List<SignLook>> pictures) {
    final s = SignSightings(), noticed = <int>[], read = <(int, int)>[];
    for (final (i, looks) in pictures.indexed) {
      final got = s.add(looks, start.add(Duration(milliseconds: 150 * i)));
      noticed.addAll(got.noticed.map((_) => i));
      read.addAll(got.read.map((r) => (i, r.what!.kmh!)));
    }
    return (noticed: noticed, read: read);
  }

  final nothing = List.filled(10, const <SignLook>[]);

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

  test('another sign needs two quite sure pictures, a single one never does', () {
    List<Seen> read(List<double> sure, [SeenSign? before]) {
      final s = SignSightings(), found = <Seen>[];
      final looks = [
        if (before != null) [shape(before, sure: .9)],
        for (final x in sure) [shape(SeenSign.stop, sure: x)],
        ...nothing,
      ];
      for (final (i, l) in looks.indexed) {
        found.addAll(s.add(l, start.add(Duration(milliseconds: 150 * i))).gone.map((r) => r.what!));
      }
      return found;
    }

    expect(read([.92, .92]), [(kmh: null, sign: SeenSign.stop)]);
    expect(read([.99]), isEmpty);
    expect(read([.85, .85]), isEmpty);
    expect(read([.92, .92], SeenSign.noEntry), isEmpty);
  });

  test('a limit and a triangle at the same post are two signs', () {
    final s = SignSightings();
    for (var i = 0; i < 3; i++) {
      s.add([sign(30, y: 90), shape(SeenSign.children, y: 40)], start.add(Duration(milliseconds: 150 * i)));
    }
    expect(s.open.map((o) => o.what), [(kmh: 30, sign: null), (kmh: null, sign: SeenSign.children)]);
  });

  test('what does not grow while the car drives on moves along with it', () {
    bool follows(double metres, double px) {
      final s = SignSightings(), end = LatLng(50 + metres / 111195, 10);
      s.add([sign(80, px: 30)], start, place: const LatLng(50, 10));
      s.add([sign(80, px: px)], start.add(const Duration(milliseconds: 500)), place: end);
      return s.open.single.follows;
    }

    expect(follows(40, 32), isTrue);
    expect(follows(40, 50), isFalse);
    expect(follows(10, 30), isFalse);
    expect(follows(170, 55), isTrue);
  });

  group('the card while aligning', () {
    void card(void Function(CameraNotes n, FakeAsync a, SignSighting Function() make) body) {
      fakeAsync((a) {
        final n = CameraNotes(() {}, () => a.getClock(start).now());
        body(n, a, () => SignSighting(sign(50), start, null));
        n.clear();
      });
    }

    const second = Duration(seconds: 1);

    test('a sign that is not read goes away without a word, after eight seconds at the latest', () {
      card((n, a, make) {
        final s = make();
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

    test('only one "noticed" in ten seconds; what is read stays as long as it is held', () {
      card((n, a, make) {
        n.noticed(make());
        a.elapse(second * 9);
        n.noticed(make());
        expect(n.note, isNull);
        for (var i = 0; i < 5; i++) {
          n.hold((kmh: 70, sign: null));
          a.elapse(second);
          n.inView([]);
          expect(n.note?.what?.kmh, 70);
        }
        a.elapse(second);
        expect(n.note, isNull);
      });
    });
  });

  /// 70, 50 and 30 on the left, [gap] m apart, passed at 60 km/h with a picture every [ms].
  /// The first is read from 24 m on, those behind it as long as one before them is in view.
  List<int> row(int ms, double phase, {double gap = 10}) {
    final s = SignSightings(), read = <int>[];
    for (var t = phase * ms; t < 12000; t += ms) {
      final x = 16.7 * t / 1000;
      final away = {70: 80 - x, 50: 80 + gap - x, 30: 80 + 2 * gap - x};
      bool inArch(double d) => d > 6 && d < 24;
      bool behind(double d) => away.values.any((a) => inArch(a) && a < d && d * .28 < a);
      final looks = [
        for (final MapEntry(key: kmh, value: d) in away.entries)
          if (inArch(d) || behind(d)) sign(kmh, x: 1632 - 2333 * 4 / d, y: 700 - 2333 / d, px: 1400 / d),
      ];
      final got = s.add(looks, start.add(Duration(microseconds: (t * 1000).round())));
      read.addAll([for (final r in got.read) r.what!.kmh!]);
    }
    return read;
  }

  test('three signs close behind each other are three signs', () {
    for (final gap in [10.0, 15.0, 25.0]) {
      for (final ms in [125, 180, 320]) {
        for (var k = 0; k < 20; k++) {
          expect(row(ms, k / 20, gap: gap).toSet(), {70, 50, 30}, reason: '$gap m, $ms ms, phase $k');
        }
      }
    }
  });

  test('with two pictures a second the last of them is still read', () {
    for (var k = 0; k < 20; k++) {
      expect(row(450, k / 20), contains(30), reason: 'phase $k');
    }
  });

  test('another number in one picture of a sign: a higher one is no more than a glimpse', () {
    List<SignSighting> after(int kmh, int then) {
      final s = SignSightings(), all = <SignSighting>[];
      for (final (i, looks) in [
        [sign(kmh, px: 60)],
        [sign(kmh, px: 60)],
        [sign(then, sure: .99, px: 50)],
        ...nothing,
      ].indexed) {
        final got = s.add(looks, start.add(Duration(milliseconds: 150 * i)));
        all.addAll(got.gone.followedBy(got.lost));
      }
      return all;
    }

    expect([for (final s in after(30, 80)) (s.what?.kmh, s.glimpse?.kmh)], unorderedEquals([(30, null), (null, 80)]));
    expect([for (final s in after(50, 30)) s.what?.kmh], unorderedEquals([50, 30]));
  });

  test('a limit seen once, and clearly, is a glimpse; what is read or poor is none', () {
    SignSighting only(SignLook look) =>
        SignSightings().add([look], start).read.firstOrNull ?? SignSighting(look, start, null);
    expect(only(sign(30, sure: .9, px: 30)).glimpse?.kmh, 30);
    expect(only(sign(30, sure: .8, px: 30)).glimpse, isNull);
    expect(only(sign(30, sure: .9, px: 20)).glimpse, isNull);
  });
}
