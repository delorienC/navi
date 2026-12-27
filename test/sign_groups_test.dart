import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/game/road_sign.dart';
import 'package:navi/logic/game/sign_kind.dart';
import 'package:navi/logic/own_marks.dart';
import 'package:navi/logic/provided_signs.dart';
import 'package:navi/services/town_gate.dart';
import 'package:navi/widgets/map_signs.dart';
import 'package:navi/widgets/provided_sign.dart';
import 'package:navi/widgets/sign_groups_layer.dart';
import 'package:navi/widgets/sign_icon.dart';
import 'package:navi/widgets/tempo_sign.dart';
import 'package:navi/widgets/town_sign.dart';

const _spot = LatLng(50, 10);

MapSign _game(SignKind k, [LatLng at = _spot]) => gameSign(RoadSign(id: k.index, kind: k, at: at));

Future<void> _pump(WidgetTester t, List<MapSign> signs, {double zoom = 17, double turned = 0}) => t.pumpWidget(
  MaterialApp(
    home: FlutterMap(
      options: MapOptions(initialCenter: _spot, initialZoom: zoom, initialRotation: turned),
      children: [SignGroupsLayer(signs: signs, car: _spot)],
    ),
  ),
);

void main() {
  // "Ortschaft, Tempo 50, Spurrillen, Überholverbot" at one place.
  final said = [
    gateSign(const TownGate(_spot, 0), 0),
    limitSign(const OwnMark(_spot, 50)),
    _game(SignKind.noOvertaking),
    _game(SignKind.unevenRoad),
  ];

  for (final turned in [0.0, 130.0]) {
    testWidgets('everything said at one place shows, none covers another (map turned $turned)', (t) async {
      await _pump(t, said, turned: turned);
      final rects = [
        t.getRect(find.byType(TownSign)),
        t.getRect(find.byType(TempoSign)),
        for (final e in find.byType(SignIcon).evaluate()) t.getRect(find.byWidget(e.widget)),
      ];
      expect(rects, hasLength(4));
      for (final (i, a) in rects.indexed) {
        for (final b in rects.skip(i + 1)) {
          expect(a.deflate(0.5).overlaps(b.deflate(0.5)), isFalse);
        }
        expect(a.left, greaterThanOrEqualTo(400 + 19.5), reason: 'right of the road and the car');
      }
    });
  }

  testWidgets('signs of the same kind show once, the newest limit wins over the older and the provided', (t) async {
    await _pump(t, [
      limitSign(const OwnMark(_spot, 70)),
      limitSign(const OwnMark(_spot, 50)),
      providedSign(const ProvidedSign.limit(_spot, 30)),
    ]);
    expect(t.widget<TempoSign>(find.byType(TempoSign)).sign, 70);
  });

  testWidgets('more than six: five and the number of the others, which are read out', (t) async {
    final handle = t.ensureSemantics();
    await _pump(t, [
      for (final k in [
        SignKind.curve,
        SignKind.wildlife,
        SignKind.children,
        SignKind.parking,
        SignKind.fuel,
        SignKind.zebra,
        SignKind.stop,
        SignKind.trafficLightHere,
      ])
        _game(k),
    ]);
    final shown = [for (final s in t.widgetList<SignIcon>(find.byType(SignIcon))) s.kind];
    expect(shown.take(3), [SignKind.trafficLightHere, SignKind.stop, SignKind.zebra]);
    expect(shown, hasLength(5));
    expect(find.text('+3'), findsOneWidget);
    expect(
      find.bySemanticsLabel('${SignKind.children.semantics} ${SignKind.parking.semantics} ${SignKind.fuel.semantics}'),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('provided: small, without the blue ring, says where it comes from, not on a far map', (t) async {
    final handle = t.ensureSemantics();
    final signs = [
      providedSign(const ProvidedSign.limit(_spot, 70)),
      providedSign(const ProvidedSign.sign(_spot, SignKind.trafficLightHere)),
      _game(SignKind.stop),
    ];
    await _pump(t, signs);
    expect(find.byType(ProvidedSignBoard), findsNWidgets(2));
    final limit = t.widget<TempoSign>(find.byType(TempoSign));
    expect((limit.provided, limit.diameter), (true, 24.0));
    expect(find.bySemanticsLabel('Tempolimit 70, aus OpenStreetMap, ohne Gewähr.'), findsOneWidget);
    await _pump(t, signs, zoom: 14.5);
    await t.pumpWidget(const SizedBox());
    await _pump(t, signs, zoom: 14.5);
    expect(find.byType(ProvidedSignBoard), findsNothing);
    expect(find.byType(SignIcon), findsOneWidget);
    handle.dispose();
  });
}
