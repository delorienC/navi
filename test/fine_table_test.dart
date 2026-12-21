import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/fine_table.dart';

void main() {
  group('overBy', () {
    test('minus 3 km/h up to 100', () {
      expect(overBy(53, 50), 0);
      expect(overBy(54, 50), 1);
      expect(overBy(100, 100), -3);
    });
    test('minus 3 percent rounded up above 100', () {
      expect(overBy(130, 100), 26); // 3.9 -> 4
      expect(overBy(150, 120), 25); // 4.5 -> 5
    });
  });

  test('table values in town and out of town', () {
    expect(fineForTier(0, inTown: true), const Fine(0, 30, 0, 0));
    expect(fineForTier(3, inTown: true), const Fine(3, 115, 1, 0));
    expect(fineForTier(5, inTown: true), const Fine(5, 260, 2, 1));
    expect(fineForTier(9, inTown: true), const Fine(9, 800, 2, 3));
    expect(fineForTier(0, inTown: false), const Fine(0, 20, 0, 0));
    expect(fineForTier(5, inTown: false), const Fine(5, 200, 1, 0));
    expect(fineForTier(8, inTown: false), const Fine(8, 600, 2, 2));
    expect(fineForTier(9, inTown: false), const Fine(9, 700, 2, 3));
  });

  test('tier borders', () {
    expect(fineTierOf(1), 0);
    expect(fineTierOf(10), 0);
    expect(fineTierOf(11), 1);
    expect(fineTierOf(30), 4);
    expect(fineTierOf(31), 5);
    expect(fineTierOf(70), 8);
    expect(fineTierOf(71), 9);
    expect(fineTierOf(200), 9);
  });

  group('FineTracker', () {
    double ms(num kmh) => kmh.toDouble(); // the tracker takes km/h

    test('nothing without limit or when not over', () {
      final t = FineTracker();
      expect(t.update(ms(80), null), isNull);
      expect(t.update(ms(53.5), 50), isNull);
    });

    test('limit 50 is town, 60 is outside', () {
      expect(FineTracker().update(ms(64), 50)!.euro, 50); // over 11, town
      expect(FineTracker().update(ms(74), 60)!.euro, 40); // over 11, outside
    });

    test('hysteresis holds the step near the border', () {
      final t = FineTracker();
      expect(t.update(ms(63.5), 50)!.tier, 0); // over 10
      expect(t.update(ms(64.5), 50)!.tier, 0); // over 11, only 1 beyond
      expect(t.update(ms(65.5), 50)!.tier, 1); // over 12
      expect(t.update(ms(64.5), 50)!.tier, 1); // over 11 stays
      expect(t.update(ms(63.5), 50)!.tier, 1); // over 10, 1 below border stays
      expect(t.update(ms(62.5), 50)!.tier, 0); // over 9
    });

    test('counts back and disappears below the limit', () {
      final t = FineTracker();
      expect(t.update(ms(90.5), 50)!.tier, 5);
      expect(t.update(ms(50), 50), isNull);
      expect(t.update(ms(63.5), 50)!.tier, 0);
    });

    test('a big jump skips steps', () {
      final t = FineTracker();
      t.update(ms(55), 50);
      expect(t.update(ms(130), 50)!.tier, 9);
    });
  });
}
