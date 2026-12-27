import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/models.dart';
import 'package:navi/services/announce_lead.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/navigation_engine.dart';

const _exit = Maneuver(type: 'off ramp', modifier: 'slight right', location: LatLng(50, 10));
const _turn = Maneuver(type: 'turn', modifier: 'right', location: LatLng(50, 10));
AnnounceLead _car(double kmh, Maneuver m) => announceLead(TravelMode.car, kmh / 3.6, m);

/// Drives 12 km straight on towards [m] at [kmh], a fix every second; gives
/// what was said and how far before.
List<(int, String)> _drive(double kmh, Maneuver m) {
  final points = [for (var i = 0; i <= 140; i++) LatLng(50 + i * 0.0009, 10)];
  final cum = cumulativeDistances(points);
  RouteStep step(Maneuver m, double along) =>
      RouteStep(maneuver: m, name: 'X', distance: 0, duration: 0, alongRoute: along);
  final said = <(int, String)>[];
  var left = 12000.0;
  final engine = NavigationEngine(
    RouteResult(
      points: points,
      steps: [
        step(Maneuver(type: 'depart', location: points.first), 0),
        step(m, 12000),
        step(Maneuver(type: 'arrive', location: points.last), cum.last),
      ],
      distance: cum.last,
      duration: 600,
      mode: TravelMode.car,
      cumulative: cum,
    ),
    onAnnounce: (t) => said.add((left.round(), t)),
  );
  final from = DateTime(2026);
  for (var s = 0; left > 0; s++) {
    left = 12000 - s * kmh / 3.6;
    if (left <= 0) break;
    engine.update(
      pointAlong(points, cum, 12000 - left),
      speed: kmh / 3.6,
      heading: 0,
      time: from.add(Duration(seconds: s)),
    );
  }
  return said.skip(1).toList(); // without "Fahren Sie los"
}

void main() {
  test('at 250 km/h an exit is said kilometres before, not one', () {
    final lead = _car(250, _exit);
    expect(lead.early, greaterThan(4000));
    expect(lead.again, greaterThan(2000));
    final said = _drive(250, _exit);
    expect(said, hasLength(3));
    expect(said[0].$1, greaterThan(4000));
    expect(said[0].$2, startsWith('In 4 Kilometern'));
    expect(said[1].$1, greaterThan(1900));
    expect(said[2].$1, inInclusiveRange(340, 420));
  });

  test('in town nothing changes', () {
    final (:early, :again, :now) = _car(50, _turn);
    expect((early, again), (1500, 400));
    expect(now, closeTo(83.3, 0.1));
    expect(_car(0, _turn), (early: 1500.0, again: 400.0, now: 60.0));
  });

  test('faster is never later, and there is always time to brake', () {
    for (final m in [_exit, _turn]) {
      var before = _car(0, m);
      for (var kmh = 10.0; kmh <= 300; kmh += 10) {
        final lead = _car(kmh, m), v = kmh / 3.6;
        expect(lead.early, greaterThanOrEqualTo(before.early));
        expect(lead.again, greaterThanOrEqualTo(before.again));
        expect(lead.early, greaterThan(lead.again * 1.5));
        expect(lead.again, greaterThan(lead.now));
        expect(lead.again / v, greaterThanOrEqualTo(20), reason: '$kmh km/h');
        before = lead;
      }
    }
    expect(_car(130, _turn).again, greaterThan(_car(130, _exit).again), reason: 'more to brake');
  });

  test('on foot and by bike as before', () {
    expect(announceLead(TravelMode.foot, 1.4, _turn), (early: 200.0, again: 50.0, now: 12.0));
    expect(announceLead(TravelMode.bike, 5, _turn), (early: 400.0, again: 120.0, now: 30.0));
  });
}
