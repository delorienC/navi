import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/models.dart';
import 'package:navi/services/navigation_engine.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/screen_service.dart';
import 'package:navi/texts_offline.dart';
import 'package:navi/widgets/head_up_view.dart';
import 'package:navi/widgets/navigation_panels.dart';

const _m = 1 / 111195.0;
LatLng _p(double north) => LatLng(50 + north * _m, 10);

RouteStep _step(String type, String? modifier, double at, {String name = 'Lindenhofstraße'}) => RouteStep(
  maneuver: Maneuver(type: type, modifier: modifier, location: _p(at)),
  name: name,
  distance: 100,
  duration: 10,
  alongRoute: at,
);

NavState _nav({bool next = false, bool after = false}) => NavState(
  nextStep: _step('continue', 'uturn', 200),
  stepAfter: _step('turn', 'left', 260, name: 'Hauptstraße'),
  distanceToNext: 200,
  remainingDistance: 5000,
  remainingDuration: 600,
  snappedPosition: _p(0),
  routeBearing: 0,
  offRoute: false,
  arrived: false,
  quietNext: next,
  quietAfter: after,
);

class _Screen implements ScreenService {
  @override
  Future<void> enterHeadUp() async {}
  @override
  Future<void> leaveHeadUp() async {}
}

Map<String, dynamic> _leg(List<List<double>> at, List<String> types, double d) => {
  'steps': [
    for (var i = 0; i < types.length; i++)
      {
        'distance': i == types.length - 1 ? 0.0 : d,
        'duration': 10.0,
        'name': 'Weg',
        'maneuver': {'type': types[i], 'location': at[i]},
      },
  ],
};

void main() {
  group('the engine marks a held turn round', () {
    RouteResult route() => RoutingService.parseOsrm({
      'code': 'Ok',
      'routes': [
        {
          'distance': 3000.0,
          'duration': 200.0,
          'geometry': {
            'coordinates': [
              [10.0, 50.0],
              [10.0, 50.027],
            ],
          },
          'legs': [
            {
              'steps': [
                {
                  'distance': 300.0,
                  'duration': 20.0,
                  'name': 'A',
                  'maneuver': {
                    'type': 'depart',
                    'location': [10.0, 50.0],
                  },
                },
                {
                  'distance': 2700.0,
                  'duration': 180.0,
                  'name': 'Lindenhofstraße',
                  'maneuver': {
                    'type': 'continue',
                    'modifier': 'uturn',
                    'location': [10.0, 50.0027],
                  },
                },
                {
                  'distance': 0.0,
                  'duration': 0.0,
                  'name': '',
                  'maneuver': {
                    'type': 'arrive',
                    'location': [10.0, 50.027],
                  },
                },
              ],
            },
          ],
        },
      ],
    }, TravelMode.car).first;

    test('after a new route the turn round within 2 km is held', () {
      final engine = NavigationEngine(route())..replaceRoute(route());
      final st = engine.update(_p(50), speed: 10, heading: 0);
      expect(st.nextStep!.maneuver.modifier, 'uturn');
      expect(st.quietNext, isTrue);
    });

    test('at the start of a navigation it is shown as it is', () {
      final st = NavigationEngine(route()).update(_p(50), speed: 10, heading: 0);
      expect(st.quietNext, isFalse);
    });
  });

  group('a stop in between is no arrival', () {
    test('a route with a stop has one depart and one arrive, no stop in between', () {
      final routes = RoutingService.parseOsrm({
        'code': 'Ok',
        'routes': [
          {
            'distance': 4000.0,
            'duration': 300.0,
            'geometry': {
              'coordinates': [
                [10.0, 50.0],
                [10.0, 50.009],
                [10.0, 50.036],
              ],
            },
            'legs': [
              _leg(
                [
                  [10.0, 50.0],
                  [10.0, 50.009],
                ],
                ['depart', 'arrive'],
                1000,
              ),
              _leg(
                [
                  [10.0, 50.009],
                  [10.0, 50.036],
                ],
                ['depart', 'arrive'],
                3000,
              ),
            ],
          },
        ],
      }, TravelMode.car);
      final types = routes.first.steps.map((s) => s.maneuver.type).toList();
      expect(types, ['depart', 'arrive']);
    });
  });

  group('what the driver sees while the turn round is held', () {
    Future<void> banner(WidgetTester tester, NavState nav, {double? maxHeight}) => tester.pumpWidget(
      MaterialApp(
        home: ManeuverBanner(
          nav: nav,
          mode: TravelMode.car,
          rerouting: false,
          gpsLost: false,
          offline: false,
          destinationName: 'Ziel',
          maxHeight: maxHeight,
        ),
      ),
    );

    testWidgets('banner: drive on, no turn round', (tester) async {
      await banner(tester, _nav(next: true, after: true));
      expect(find.text(OfflineTexts.keepGoing), findsOneWidget);
      expect(find.textContaining('Wenden'), findsNothing);
      expect(find.byIcon(Icons.straight), findsWidgets);
      expect(find.text('200 m'), findsNothing, reason: 'no distance to the held turn');
    });

    testWidgets('banner: "Dann" shows no turn round either', (tester) async {
      await banner(tester, _nav(after: true));
      expect(find.text('Dann'), findsNothing, reason: 'driving on is nothing to announce');
    });

    testWidgets('banner: a turn round that is not held is shown', (tester) async {
      await banner(tester, _nav());
      expect(find.textContaining('Wenden'), findsOneWidget);
    });

    testWidgets('banner in landscape: drive on', (tester) async {
      await banner(tester, _nav(next: true), maxHeight: 160);
      expect(find.text(OfflineTexts.keepGoing), findsOneWidget);
      expect(find.textContaining('Wenden'), findsNothing);
      expect(find.text('200 m'), findsNothing);
    });

    testWidgets('head-up view: drive on', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: HeadUpView(
            nav: _nav(next: true),
            mode: TravelMode.car,
            speed: 13.9,
            gpsLost: false,
            rerouting: false,
            showHint: false,
            onHintSeen: () {},
            onClose: () {},
            screen: _Screen(),
          ),
        ),
      );
      expect(find.text(OfflineTexts.keepGoing), findsOneWidget);
      expect(find.textContaining('Wenden'), findsNothing);
      expect(find.text('200 m'), findsNothing);
    });

    testWidgets('a turn round that is not held keeps its distance', (tester) async {
      await banner(tester, _nav());
      expect(find.text('200 m'), findsOneWidget);
    });
  });
}
