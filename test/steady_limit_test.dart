import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/speed_watch.dart';
import 'package:navi/models.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/speed_limit.dart';
import 'package:navi/services/speed_limit_tracker.dart';
import 'package:navi/services/speed_way.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

const _metre = 1 / 111195.0;
LatLng _at(double north, [double east = 0]) => LatLng(50 + north * _metre, 10 + east * _metre * 1.55);

/// The limit does not jump while the car stays on its road.
void main() {
  SpeedWay way(int id, String highway, String? limit, List<LatLng> line, {String? only}) => SpeedWay.fromTags(
    id,
    line,
    {'highway': highway, 'maxspeed': ?limit, 'oneway': 'yes', 'maxspeed:conditional': ?only},
  );

  /// Drives north from [from] to [to], [east] metres beside the road; the
  /// limits shown, each once.
  List<int?> drive(SpeedLimitTracker t, double from, double to, {double east = 0}) {
    final out = <int?>[];
    for (var m = from; m <= to; m += 12) {
      final l = t.update(_at(m, east), 0);
      final shown = l.showable ? l.kmh : null;
      if (out.isEmpty || out.last != shown) out.add(shown);
    }
    return out;
  }

  group('where the map cuts the road in two and an exit begins', () {
    final ways = [
      way(1, 'motorway', '120', [_at(0), _at(500)]),
      way(2, 'motorway', '120', [_at(500), _at(1500)]),
      way(3, 'motorway_link', '50', [_at(500), _at(560, 5), _at(700, 40), _at(900, 120)]),
    ];

    test('the car on the road keeps its limit, though the exit is nearer', () {
      final t = SpeedLimitTracker(SpeedWayIndex()..addAll(ways));
      expect(drive(t, 0, 1400, east: 4), [null, 120]);
    });

    test('the car that takes the exit gets the limit of the exit', () {
      final t = SpeedLimitTracker(SpeedWayIndex()..addAll(ways));
      drive(t, 0, 500, east: 4);
      SpeedLimit? l;
      for (final p in [_at(560, 5), _at(630, 22), _at(700, 40), _at(720, 48)]) {
        l = t.update(p, 22);
      }
      expect(l, const SpeedLimit.kmh(50));
    });
  });

  test('from a small street onto a big one the big one counts at once', () {
    final t = SpeedLimitTracker(
      SpeedWayIndex()..addAll([
        way(1, 'residential', '30', [_at(0), _at(500)]),
        way(2, 'primary', '70', [_at(500), _at(1500)]),
        way(3, 'residential', '30', [_at(500), _at(560, 6), _at(700, 60)]),
      ]),
    );
    expect(drive(t, 0, 700, east: 1), [null, 30, 70]);
  });

  group('a piece of the road without a value', () {
    SpeedLimitTracker road(double end, {String? behind = '70', String kind = 'primary', String? only}) =>
        SpeedLimitTracker(
          SpeedWayIndex()..addAll([
            way(1, 'primary', '70', [_at(0), _at(500)]),
            way(2, kind, only == null ? null : '70', [_at(500), _at(end)], only: only),
            way(3, 'primary', behind, [_at(end), _at(end + 600)]),
          ]),
        );

    test('short, with the same limit behind it: the limit stays', () {
      expect(drive(road(600), 0, 1000), [null, 70]);
    });

    test('long, or with another limit behind it, or another road: nothing is guessed', () {
      expect(drive(road(900), 0, 800), [null, 70, null]);
      expect(drive(road(600, behind: '50'), 0, 1000), [null, 70, null, 50]);
      expect(drive(road(600, kind: 'secondary'), 0, 1000), [null, 70, null, 70]);
    });

    test('a limit that holds only at times is never bridged', () {
      expect(drive(road(600, only: '30 @ (22:00-06:00)'), 0, 1000), [null, 70, null, 70]);
    });
  });

  group('a new route', () {
    late SpeedWatch watch;
    late Completer<void> net;
    final route = RoutingService.parseOsrm(osrmNorth(), TravelMode.car).first;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      net = Completer()..complete();
      watch = SpeedWatch(
        OverpassService(
          client: MockClient((_) async {
            await net.future;
            return http.Response(
              '{"elements":[{"type":"way","id":1,"tags":{"highway":"primary","maxspeed":"70"},'
              '"geometry":[{"lat":50.0,"lon":10.0},{"lat":50.02,"lon":10.0}]}]}',
              200,
            );
          }),
          wait: (_) async {},
        ),
        storage: StorageService(),
      );
      watch.start(route);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      watch.update(_at(300), 0, 14, along: 300);
      watch.update(_at(314), 0, 14, along: 314);
      expect(watch.shownLimit, 70);
      net = Completer(); // from here on the network does not answer
    });
    tearDown(() => watch.dispose());

    test('keeps the limit while its roads are loading', () {
      watch.start(route);
      expect(watch.shownLimit, 70);
      for (var i = 0; i < 4; i++) {
        watch.update(_at(330.0 + i * 14), 0, 14, along: 330.0 + i * 14);
        expect(watch.shownLimit, 70);
      }
    });

    test('so does the free drive after the end of the route', () {
      watch.stop();
      watch.startFree();
      for (var i = 0; i < 4; i++) {
        watch.update(_at(330.0 + i * 14), 0, 14);
        expect(watch.shownLimit, 70);
      }
    });

    test('on another road the old limit does not stay', () {
      watch.start(route);
      watch.update(_at(330, 400), 0, 14, along: 330);
      watch.update(_at(344, 400), 0, 14, along: 344);
      expect(watch.shownLimit, isNull);
    });
  });
}
