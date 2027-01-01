import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/route_wish.dart';
import 'package:navi/services/geo_math.dart';
import 'package:navi/services/offline_router.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

LatLng _p(double n, double e) => LatLng(50 + n / 111195, 10 + e / (111195 * 0.6428));

RouteResult _line(List<LatLng> points, {Set<RouteWish> wishes = const {}}) {
  final cum = cumulativeDistances(points);
  return RouteResult(
    points: points,
    steps: const [],
    distance: cum.last,
    duration: cum.last / 10,
    mode: TravelMode.car,
    cumulative: cum,
  ).copyWith(wishes: wishes);
}

/// A phone that finds no way until [found] is set; [kept] is what it was
/// asked to lead back to.
class _Phone extends OfflineRouter {
  RouteResult? found;
  final kept = <List<LatLng>>[];
  _Phone() : super(() async => const []);

  @override
  Future<List<RouteResult>> wished(
    LatLng from,
    LatLng to,
    List<RouteWish> wishes, {
    double? heading,
    List<LatLng> avoid = const [],
    List<List<LatLng>> refused = const [],
    List<LatLng> back = const [],
    List<List<LatLng>> closed = const [],
    List<LatLng> keep = const [],
  }) async {
    if (wishes.single.isNice) kept.add(keep);
    return [?found];
  }
}

void main() {
  testWidgets('after a stretch on the fastest route the next one leads back to the scenic one', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final phone = _Phone();
    final c = NaviController(
      location: TestLocation(),
      storage: StorageService(),
      voice: TestVoice(),
      keepAwake: TestKeepAwake(),
      router: RoutingService(localRouter: phone, client: MockClient((_) async => jsonResponse(osrmNorth(east: 160)))),
      overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
      traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
    );
    addTearDown(c.dispose);
    Future<void> settle() => tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));

    c.applyPosition(_p(0, 0), heading: 0, speed: 10);
    await tester.runAsync(() => c.selectPlace(Place(name: 'Ziel', subtitle: '', location: _p(2000, 0))));
    final scenic = _line([_p(0, 0), _p(2000, 0)], wishes: {RouteWish.scenic});
    c.plan
      ..routes = [scenic]
      ..selected = 0
      ..wish = RouteWish.scenic;
    c.startNavigation();

    // Round the block: the phone finds nothing, the server knows the fastest.
    for (var e = 100.0; e <= 160; e += 20) {
      c.applyPosition(_p(0, e), heading: 90, speed: 10);
    }
    await settle();
    expect(phone.kept, hasLength(1));
    expect(c.engine!.route.wishes, isNot(contains(RouteWish.scenic)));

    // Off that one, too: now the phone is asked for the way back to the scenic one.
    phone.found = _line([_p(500, 400), _p(1000, 0), _p(2000, 0)], wishes: {RouteWish.scenic});
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 8)));
    for (var e = 340.0; e <= 400; e += 20) {
      c.applyPosition(_p(500, e), heading: 90, speed: 10);
    }
    await settle();
    expect(phone.kept, hasLength(2));
    final way = phone.kept.last;
    expect(distanceMeters(way.first, _p(500, 0)), lessThan(20), reason: 'from where the car is on');
    expect(distanceMeters(way.last, _p(2000, 0)), lessThan(20));
    expect(c.engine!.route.wishes, contains(RouteWish.scenic));
    await tester.pump(const Duration(seconds: 40));
  });
}
