import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/logic/own_marks.dart';
import 'package:navi/logic/provided_signs.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/texts_sign_dots.dart';
import 'package:navi/widgets/map_signs.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/sign_dots_layer.dart';

const _spot = LatLng(50, 10);

MapSign _game(SignKind k, [LatLng at = _spot]) => gameSign(RoadSign(id: k.index, kind: k, at: at));

Future<void> _pump(WidgetTester t, List<MapSign> signs, {double zoom = 17, double turned = 0}) => t.pumpWidget(
  MaterialApp(
    home: FlutterMap(
      key: UniqueKey(),
      options: MapOptions(initialCenter: _spot, initialZoom: zoom, initialRotation: turned),
      children: [SignDotsLayer(signs: signs)],
    ),
  ),
);

void main() {
  testWidgets('signs of one place share one dot on the exact spot, which names them all', (t) async {
    final handle = t.ensureSemantics();
    for (final turned in [0.0, 130.0]) {
      await _pump(t, [
        gateSign(const TownGate(_spot, 0), 0),
        limitSign(const OwnMark(_spot, 50)),
        _game(SignKind.noOvertaking),
      ], turned: turned);
      expect(find.byType(SignDot), findsOneWidget);
      expect(t.getCenter(find.byType(SignDot)), offsetMoreOrLessEquals(const Offset(400, 300), epsilon: 1));
      expect(t.getSize(find.byType(SignDot)), const Size(18, 18));
      expect(
        find.bySemanticsLabel(
          '3 Schilder: Ortsgrenze, Anfang. Dein Limit 50. Von dir eingetragen. ${SignKind.noOvertaking.semantics}.',
        ),
        findsOneWidget,
      );
    }
    handle.dispose();
  });

  testWidgets('dots stand apart where they do not touch', (t) async {
    // At zoom 17 a dp is about 0.77 m.
    await _pump(t, [_game(SignKind.stop), _game(SignKind.curve, const LatLng(50.00005, 10))]);
    expect(find.byType(SignDot), findsOneWidget);
    await _pump(t, [_game(SignKind.stop), _game(SignKind.curve, const LatLng(50.0003, 10))]);
    expect(find.byType(SignDot), findsNWidgets(2));
  });

  testWidgets('of equal signs in a dot only the newest is named', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, [
      limitSign(const OwnMark(_spot, 70)),
      limitSign(const OwnMark(_spot, 50)),
      providedSign(const ProvidedSign.limit(_spot, 30)),
    ]);
    expect(find.bySemanticsLabel('Schild: Dein Limit 70. Von dir eingetragen.'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('one from OpenStreetMap says so and is not on a far map', (t) async {
    final handle = t.ensureSemantics();
    final signs = [providedSign(const ProvidedSign.limit(_spot, 70))];
    await _pump(t, signs);
    expect(find.bySemanticsLabel('Schild: Tempolimit 70, aus OpenStreetMap, ohne Gewähr.'), findsOneWidget);
    await _pump(t, signs, zoom: 14.5);
    expect(find.byType(SignDot), findsNothing);
    handle.dispose();
  });

  test('the dots are on until the driver hides them, and that is kept', () {
    expect(MapViewSettings.decode(null).signDots, isTrue);
    expect(MapViewSettings.decode(const MapViewSettings().copyWith(signDots: false).encode()).signDots, isFalse);
  });

  testWidgets('the switch stands in the map view', (t) async {
    var view = const MapViewSettings();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapViewPanel(settings: view, onChanged: (v) => view = v),
        ),
      ),
    );
    await t.ensureVisible(find.text(SignDotTexts.switchTitle));
    await t.tap(find.text(SignDotTexts.switchTitle));
    expect(view.signDots, isFalse);
  });
}
