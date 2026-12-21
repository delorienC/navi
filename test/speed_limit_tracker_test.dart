import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/speed_limit_tracker.dart';
import 'package:navi/services/speed_way.dart';

SpeedWay road(int id, double lat, String maxspeed) => SpeedWay.fromTags(
    id,
    [for (var i = 0; i <= 10; i++) LatLng(lat, 8 + i * 0.0005)],
    {'highway': 'primary', 'maxspeed': maxspeed});

void main() {
  const onA = LatLng(50.0, 8.0025);
  const onB = LatLng(50.001, 8.0025);
  const nowhere = LatLng(50.01, 8.0025);
  late SpeedLimitTracker tracker;

  setUp(() {
    final index = SpeedWayIndex()..addAll([road(1, 50.0, '50'), road(2, 50.001, '30')]);
    tracker = SpeedLimitTracker(index);
  });

  test('starts unknown and needs two fixes to show a limit', () {
    expect(tracker.current, SpeedLimit.unknown);
    expect(tracker.update(onA, 90), SpeedLimit.unknown);
    expect(tracker.update(onA, 90), const SpeedLimit.kmh(50));
  });

  test('a single odd fix at a crossing does not flicker', () {
    tracker.update(onA, 90);
    tracker.update(onA, 90);
    expect(tracker.update(onB, 90), const SpeedLimit.kmh(50));
    expect(tracker.update(onA, 90), const SpeedLimit.kmh(50));
    expect(tracker.update(onB, 90), const SpeedLimit.kmh(50)); // counter started over
    expect(tracker.update(onB, 90), const SpeedLimit.kmh(30));
  });

  test('losing the road gives unknown after confirmation, not a stale limit', () {
    tracker.update(onA, 90);
    tracker.update(onA, 90);
    expect(tracker.update(nowhere, 90), const SpeedLimit.kmh(50));
    expect(tracker.update(nowhere, 90), SpeedLimit.unknown);
  });

  test('confirmations can be raised', () {
    final slow = SpeedLimitTracker(SpeedWayIndex()..addAll([road(1, 50.0, '50')]), confirmations: 3);
    slow.update(onA, 90);
    slow.update(onA, 90);
    expect(slow.current, SpeedLimit.unknown);
    expect(slow.update(onA, 90), const SpeedLimit.kmh(50));
  });

  test('reset forgets the limit', () {
    tracker.update(onA, 90);
    tracker.update(onA, 90);
    tracker.reset();
    expect(tracker.current, SpeedLimit.unknown);
  });
}
