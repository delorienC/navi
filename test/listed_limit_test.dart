import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/ahead_plans.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/logic/listed_limit.dart';

AheadSpot _limit(int kmh, double along, {bool own = false}) =>
    AheadSpot('k$kmh$along', AheadKind.limit, along, kmh: kmh, own: own);

void main() {
  const v = 14.0; // about 50 km/h

  test('a higher limit of the map is listed, too', () {
    final l = nextListedLimit(spots: [_limit(100, 400)], base: 0, plans: [], speedMs: v, current: 50);
    expect(l?.kmh, 100);
    expect(l?.left, 400);
  });

  test('the driver\'s limit goes before the map on the same place, each place once', () {
    final l = nextListedLimit(
      spots: [_limit(70, 300), _limit(50, 320, own: true)],
      base: 0,
      plans: [],
      speedMs: v,
      current: 100,
    );
    expect(l?.kmh, 50);
    expect(l?.own, isTrue);
  });

  test('of two limits one behind the other only the nearest shows', () {
    final l = nextListedLimit(spots: [_limit(30, 450), _limit(70, 200)], base: 0, plans: [], speedMs: v, current: 50);
    expect(l?.kmh, 70);
  });

  test('a limit shows from 500 m, far too far away it does not', () {
    expect(nextListedLimit(spots: [_limit(30, 600)], base: 0, plans: [], speedMs: v, current: 50), isNull);
    expect(nextListedLimit(spots: [_limit(30, 480)], base: 0, plans: [], speedMs: v, current: 50)?.kmh, 30);
  });

  test('fast cars see it earlier: the way to coast down is the lead', () {
    // 130 km/h to 30 km/h needs more than 500 m
    expect(nextListedLimit(spots: [_limit(30, 540)], base: 0, plans: [], speedMs: 36, current: 130)?.kmh, 30);
  });

  test('the limit in force is no news', () {
    expect(nextListedLimit(spots: [_limit(50, 300)], base: 0, plans: [], speedMs: v, current: 50), isNull);
  });

  test('amber only when over the limit + 10 km/h inside the braking way', () {
    final far = nextListedLimit(spots: [_limit(30, 480)], base: 0, plans: [], speedMs: 20, current: 70);
    expect(far?.tooFast, isFalse, reason: 'plenty of room to coast');
    final near = nextListedLimit(spots: [_limit(30, 100)], base: 0, plans: [], speedMs: 20, current: 70);
    expect(near?.tooFast, isTrue);
    final slow = nextListedLimit(spots: [_limit(30, 100)], base: 0, plans: [], speedMs: 38 / 3.6, current: 70);
    expect(slow?.tooFast, isFalse, reason: '38 is not above 30 + 10');
  });

  test('what the driver said goes before the map, with the distance to count down', () {
    final plan = AheadPlan(0, PlanKind.limit, 300, 100, kmh: 70);
    final l = nextListedLimit(spots: [_limit(80, 210)], base: 0, plans: [plan], speedMs: v, current: 50);
    expect(l?.kmh, 70);
    expect(l?.left, 200);
  });
}
