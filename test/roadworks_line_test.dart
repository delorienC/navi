import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/detour.dart';
import 'package:navi/logic/road_report.dart';
import 'package:navi/models.dart';
import 'package:navi/services/routing_service.dart';

const _metre = 1 / 111195.0;

/// A 2 km route straight north from (50.0, 10.0).
RouteResult _north() => RoutingService.parseOsrm({
      'code': 'Ok',
      'routes': [
        {
          'distance': 2000.0,
          'duration': 143.0,
          'geometry': {
            'coordinates': [
              [10.0, 50.0],
              [10.0, 50.009],
              [10.0, 50.018]
            ]
          },
          'legs': [
            {'steps': []}
          ],
        }
      ],
    }, TravelMode.car).first;

RoadReport _works(LatLng at, {LatLng? end}) => RoadReport(
    id: 'w', kind: ReportKind.roadworks, position: at, madeAt: DateTime(2026, 12, 21, 9), kmh: 60, end: end);

void main() {
  const onRoute = LatLng(50.0 + 500 * _metre, 10.0);
  const laterOnRoute = LatLng(50.0 + 900 * _metre, 10.0);
  const farAway = LatLng(50.2, 8.6);

  test('ended roadworks on the route follow the route', () {
    final line = roadworksLine(_works(onRoute, end: laterOnRoute), _north());
    expect(line.length, greaterThanOrEqualTo(2));
    expect(const Distance()(line.first, onRoute), closeTo(0, 3));
    expect(const Distance()(line.last, laterOnRoute), closeTo(0, 3));
  });

  test('ended roadworks off the route draw no straight line across the map', () {
    expect(roadworksLine(_works(farAway, end: onRoute), _north()), isEmpty);
    expect(roadworksLine(_works(onRoute, end: farAway), _north()), isEmpty);
  });

  test('ended roadworks without a route draw no line, only the sign', () {
    expect(roadworksLine(_works(onRoute, end: laterOnRoute), null), isEmpty);
  });

  test('roadworks that go on show the 150 m before the mark', () {
    final line = roadworksLine(_works(onRoute), _north());
    expect(const Distance()(line.first, onRoute), closeTo(150, 3));
  });
}
