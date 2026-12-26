import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/navi_controller.dart';
import 'package:navi/models.dart';
import 'package:navi/services/storage_service.dart';
import 'package:navi/texts_offline.dart';
import 'package:navi/widgets/road_data_page.dart';
import 'package:navi/widgets/search_panel.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fakes.dart';

void main() {
  late NaviController c;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    c = NaviController(location: TestLocation(), storage: StorageService(), voice: TestVoice(), keepAwake: TestKeepAwake());
    c.search
      ..query = 'Neustadt'
      ..offline = true
      ..error = OfflineTexts.searchOfflineNote
      ..results = [
        for (final (i, sign) in PlaceSign.values.indexed)
          Place(name: 'Ort $i', subtitle: 'Ortsteil bei Altenau am sehr langen Fluss', location: LatLng(50.0 + i, 9), sign: sign),
      ];
  });
  tearDown(() => c.dispose());

  Future<void> show(WidgetTester tester, Size size, {double text = 1, double keyboard = 0}) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1
      ..viewInsets = FakeViewPadding(bottom: keyboard);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearAllTestValues();
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(resizeToAvoidBottomInset: false, body: Align(alignment: Alignment.topCenter, child: SearchList(controller: c)))));
  }

  for (final (size, text, keyboard) in const [
    (Size(360, 780), 1.0, 300.0), (Size(320, 568), 2.0, 250.0), (Size(780, 360), 1.3, 190.0), //
  ]) {
    testWidgets('$size x$text: the list ends above the keyboard, with a sign for each kind', (tester) async {
      await show(tester, size, text: text, keyboard: keyboard);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(SearchList)).height, lessThanOrEqualTo((size.height - keyboard) * 0.55 + 8.1));
      for (final icon in [Icons.home, Icons.work, Icons.history, Icons.location_city, Icons.signpost]) {
        await tester.scrollUntilVisible(find.byIcon(icon), 30, scrollable: find.byType(Scrollable).first);
      }
    });
  }

  testWidgets('a house number: the note says that Navi leads to the street', (tester) async {
    c.search.noHouses = true;
    await show(tester, const Size(360, 780));
    expect(find.text(OfflineTexts.searchNoHouses), findsOneWidget);
    expect(find.text(OfflineTexts.searchOfflineNote), findsNothing);
  });

  testWidgets('no state on the phone: a tap opens the offline maps', (tester) async {
    c.search
      ..results = []
      ..noState = true
      ..error = OfflineTexts.searchNoState;
    await show(tester, const Size(360, 780));
    await tester.tap(find.text(OfflineTexts.searchNoState));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RoadDataPage), findsOneWidget);
  });
}
