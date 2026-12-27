import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/logic/return_route.dart';
import 'package:navi/models.dart';
import 'package:navi/services/geocoding_service.dart';
import 'package:navi/services/overpass_service.dart';
import 'package:navi/services/routing_service.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/services/traffic_service.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/search_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';
import 'support/memory_dir.dart';

const _file = 'return_route.json';
const _start = LatLng(50, 10);
const _goal = LatLng(50.018, 10);

/// A folder whose writes wait and whose deletes can fail.
class _Dir extends MemoryDir {
  Completer<void>? holdWrite;
  bool failDeletes = false;

  @override
  Future<void> write(String name, String text) async {
    await holdWrite?.future;
    await super.write(name, text);
  }

  @override
  Future<void> delete(String name) async {
    if (failDeletes) throw const FileSystemException('locked');
    await super.delete(name);
  }
}

RoutingService _router([Completer<void>? hold]) => RoutingService(client: MockClient((_) async {
      await hold?.future;
      return jsonResponse(osrmNorth());
    }));

Future<RouteResult> _aRoute() async => (await _router().route(_goal, _start)).first;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Dir dir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = _Dir();
    ReturnRoutes.overrideDir = dir;
  });
  tearDown(() => ReturnRoutes.overrideDir = null);

  NaviController build() => NaviController(
        location: TestLocation(),
        geocoder: GeocodingService(client: MockClient((_) async => jsonResponse({'features': []}))),
        router: _router(),
        storage: StorageService(),
        voice: TestVoice(),
        keepAwake: TestKeepAwake(),
        overpass: OverpassService(client: MockClient((_) async => jsonResponse({'elements': []})), wait: (_) async {}),
        traffic: TrafficService(client: MockClient((_) async => http.Response('[]', 200))),
      );

  test('clearing removes the way back, also a half written one, and it is not offered again', () async {
    final returns = ReturnRoutes(dir);
    await returns.save(await _aRoute());
    dir.files['$_file.tmp'] = '{';
    expect(await returns.pick(_start, _goal, TravelMode.car), isNotNull);
    expect(await returns.clear(), isTrue);
    expect(dir.files, isEmpty);
    expect(await returns.pick(_start, _goal, TravelMode.car), isNull);
    expect(returns.kept.value, isFalse);
  });

  test('an answer still on its way does not bring the file back', () async {
    final returns = ReturnRoutes(dir), hold = Completer<void>(), route = await _aRoute();
    final saving = returns.saveBack(_router(hold), route, TravelMode.car);
    await returns.clear();
    hold.complete();
    await saving;
    expect(dir.files, isEmpty);
  });

  test('a write still running is followed by the delete', () async {
    final returns = ReturnRoutes(dir), route = await _aRoute();
    dir.holdWrite = Completer<void>();
    final saving = returns.save(route);
    final clearing = returns.clear();
    await Future<void>.delayed(Duration.zero);
    dir.holdWrite!.complete();
    await Future.wait([saving, clearing]);
    expect(dir.files, isEmpty);
  });

  test('a file that cannot be deleted is reported and stays on offer for deleting', () async {
    final returns = ReturnRoutes(dir);
    await returns.save(await _aRoute());
    dir.failDeletes = true;
    expect(await returns.clear(), isFalse);
    expect(returns.kept.value, isTrue);
  });

  Future<void> show(WidgetTester tester, NaviController c) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SearchList(controller: c))));
    await tester.pumpAndSettle();
  }

  Future<void> clearByButton(WidgetTester tester) async {
    await tester.tap(find.text(Texts.clearHistoryButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rückweg'), findsOneWidget);
    await tester.tap(find.text(Texts.clearHistoryYes));
    await tester.pumpAndSettle();
  }

  testWidgets('a destination by long press alone offers the button, which deletes the way back', (tester) async {
    final c = build();
    addTearDown(c.dispose);
    await tester.runAsync(() async {
      c.applyPosition(_start);
      await c.setDestinationAt(_goal);
      c.startNavigation();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      c.stopNavigation();
      c.closeDestination();
    });
    expect(c.search.recent, isEmpty);
    expect(dir.files, contains(_file));
    await show(tester, c);
    await clearByButton(tester);
    expect(dir.files, isEmpty);
    expect(find.text(Texts.clearHistoryDone), findsOneWidget);
    expect(find.text(Texts.clearHistoryButton), findsNothing);
  });

  testWidgets('a way back from an earlier run offers the button; a failed delete is not called done', (tester) async {
    dir.files[_file] = 'kept from before';
    dir.failDeletes = true;
    final c = build();
    addTearDown(c.dispose);
    await show(tester, c);
    await clearByButton(tester);
    expect(find.text(Texts.clearHistoryDone), findsNothing);
    expect(find.text(Texts.clearHistoryFailed), findsOneWidget);
    expect(find.text(Texts.clearHistoryButton), findsOneWidget);
  });
}
