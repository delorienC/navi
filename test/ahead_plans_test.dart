import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/ahead_plans.dart';
import 'package:navi/logic/game/sign_kind.dart';

const _a = LatLng(50.0, 10.0);
LatLng _north(double m) => LatLng(50.0 + m / 111195, 10.0);

void main() {
  test('the lead grows with the speed and the drop to the sign, at least 500 m', () {
    expect(AheadPlans.leadMeters(8, 50), 500); // slower than the sign: 500 m
    final fast = AheadPlans.leadMeters(36, 30); // 130 km/h to 30 km/h
    expect(fast, greaterThan(500));
    expect(AheadPlans.leadMeters(36, 30), greaterThan(AheadPlans.leadMeters(25, 30)));
  });

  test('a limit shows in the list only when near enough, nearest first', () {
    final plans = AheadPlans();
    plans.add(PlanKind.limit, 3000, kmh: 50, onRoute: true);
    plans.add(PlanKind.limit, 400, kmh: 70, onRoute: true);
    plans.add(PlanKind.signs, 100, signs: const [SignKind.stop], onRoute: true);
    expect(plans.visibleLimits(14).map((p) => p.kmh), [70]);
    expect(plans.limits.map((p) => p.kmh), [70, 50]);
  });

  test('the car at the sign makes the input, not before; the count goes down', () {
    final plans = AheadPlans();
    final arrived = <AheadPlan>[];
    plans.onArrive = (p, at, heading) => arrived.add(p);
    plans.add(PlanKind.limit, 100, kmh: 70, onRoute: true, at: _a);
    plans.feed(_a, 14, 0);
    plans.feed(_north(60), 14, 0);
    expect(arrived, isEmpty);
    expect(plans.limits.single.left, closeTo(40, 1));
    plans.feed(_north(110), 14, 0);
    expect(arrived.single.kmh, 70);
    expect(plans.isEmpty, isTrue);
  });

  test('amber when more than 10 km/h too fast', () {
    final p = AheadPlan(0, PlanKind.limit, 300, 0, kmh: 50);
    expect(p.tooFast(59 / 3.6), isFalse);
    expect(p.tooFast(70 / 3.6), isTrue);
  });
}
