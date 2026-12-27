import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/widgets/speedometer.dart';

import 'support/harness.dart';

const _prefs = <String, Object>{
  'note_settings': '{"ask":false,"send":false}',
  'trip_inputs': ['{"id":0,"kind":"unclear","lat":50.0,"lon":10.0,"t":0,"heard":"Tempo"}'],
};

void main() {
  for (final size in const [Size(412, 915), Size(360, 760)]) {
    testWidgets('$size: the open menu ends above the speedometer, its switches in one line', (tester) async {
      await runNavi(tester, size, FakeServers(), prefs: _prefs, (gps, settle) async {
        // Driving without a route: the menu holds its most entries.
        for (var s = 0; s < 14; s++) {
          final p = fix(50 + s * 0.00012, 10, speed: 14);
          gps.positions.add(
            Position.fromMap({...p.toJson(), 'timestamp': p.timestamp.millisecondsSinceEpoch + s * 1000}),
          );
          await settle();
        }
        await openMenu(tester, settle);
        final menu = tester.getRect(find.byType(RawScrollbar));
        final speed = tester.getRect(find.byType(Speedometer));
        expect(menu.bottom, lessThanOrEqualTo(speed.top + 0.5));
        expect(tester.widget<RawScrollbar>(find.byType(RawScrollbar)).thickness, greaterThanOrEqualTo(4));

        // Every switch at the same place, also the one with the long note.
        final list = find.descendant(of: find.byType(RawScrollbar), matching: find.byType(Scrollable));
        await tester.scrollUntilVisible(find.text('Testmodus'), 80, scrollable: list.first);
        await settle();
        await tester.tap(find.text('Testmodus'));
        await settle();
        final switches = find.byType(Switch, skipOffstage: false);
        final rights = {
          for (var i = 0; i < switches.evaluate().length; i++) tester.getRect(switches.at(i)).right.round(),
        };
        expect(switches.evaluate().length, greaterThan(1));
        expect(rights, hasLength(1));
        await tester.tap(find.text('Testmodus'));
        await settle();
      });
    });
  }
}
