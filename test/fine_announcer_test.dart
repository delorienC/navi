import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/fine_announcer.dart';
import 'package:navi/logic/fine_table.dart';

void main() {
  Fine f(int tier) => fineForTier(tier, inTown: true);

  test('announces only a step up that brings points', () {
    var t = DateTime(2026);
    final a = FineAnnouncer(now: () => t);
    expect(a.update(null), isFalse);
    expect(a.update(f(0)), isFalse); // no points
    expect(a.update(f(1)), isFalse);
    expect(a.update(f(3)), isTrue); // 1 point
    expect(a.update(f(3)), isFalse); // same step
  });

  test('never when going back, at most every 15 seconds', () {
    var t = DateTime(2026);
    final a = FineAnnouncer(now: () => t);
    expect(a.update(f(3)), isTrue);
    expect(a.update(f(2)), isFalse);
    t = t.add(const Duration(seconds: 5));
    expect(a.update(f(5)), isFalse); // too soon
    expect(a.update(f(5)), isFalse);
    t = t.add(const Duration(seconds: 20));
    expect(a.update(f(6)), isTrue);
  });

  test('after the fine went away the next one is announced again', () {
    var t = DateTime(2026);
    final a = FineAnnouncer(now: () => t);
    expect(a.update(f(3)), isTrue);
    expect(a.update(null), isFalse);
    t = t.add(const Duration(seconds: 16));
    expect(a.update(f(3)), isTrue);
  });
}
