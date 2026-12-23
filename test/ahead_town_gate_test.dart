import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/ahead_scan.dart';
import 'package:navi/logic/ahead_tracker.dart';
import 'package:navi/models.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/town_gate.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double m) => LatLng(50 + m * _metre, 10.0);

void main() {
  final route = RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first;
  final scan = AheadScan();

  test('a town begins ahead: the 50 is announced like a limit of the driver', () {
    final spots = scan.townGates([TownGate(_at(500), 0)], route, 100, 100, inTown: false);
    expect(spots.single.kind, AheadKind.limit);
    expect(spots.single.kmh, 50);
    expect(spots.single.own, isTrue);
    expect(spots.single.along, closeTo(500, 30));
  });

  test('on the way back the same border ends the town', () {
    final g = [TownGate(_at(500), 180)]; // into the town means south: north is out
    expect(scan.townGates(g, route, 100, 50, inTown: true).single.kind, AheadKind.limitEnds);
    expect(scan.townGates(g, route, 100, 100, inTown: false), isEmpty);
  });

  test('no hint for a 50 when the car drives slower already, or the border is behind', () {
    expect(scan.townGates([TownGate(_at(500), 0)], route, 100, 30, inTown: false), isEmpty);
    expect(scan.townGates([TownGate(_at(500), 0)], route, 600, 100, inTown: false), isEmpty);
  });

  test('a border across the route and one far off the route give no hint', () {
    expect(scan.townGates([TownGate(_at(500), 90)], route, 100, 100, inTown: false), isEmpty);
    expect(scan.townGates([const TownGate(LatLng(50.005, 10.01), 0)], route, 100, 100, inTown: false), isEmpty);
  });

  test('for the list a town border is also a limit when the car drives slower already', () {
    final spots = scan.townGates([TownGate(_at(500), 0)], route, 100, 30, inTown: false, higher: true);
    expect(spots.single.kmh, 50);
  });
}
