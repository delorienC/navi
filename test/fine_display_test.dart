import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navi/logic/map_view.dart';
import 'package:navi/texts.dart';
import 'package:navi/widgets/fine_lines.dart';
import 'package:navi/widgets/led_digits.dart';
import 'package:navi/widgets/led_lamps.dart';
import 'package:navi/widgets/map_view_sheet.dart';
import 'package:navi/widgets/speedometer.dart';

void main() {
  double ms(num kmh) => kmh / 3.6;
  Widget app(Widget child) => MaterialApp(home: Center(child: child));
  // A unit that is lit (a dark one is only the shading of its place).
  Finder lit(String unit) => find.byWidgetPredicate(
    (w) => w is Text && w.data == unit && (w.style?.color?.a ?? 1) > FineLine.unitUnlit + 0.1,
  );
  Finder any(String unit) => find.text(unit);
  Speedometer meter(
    num kmh, {
    int? limit = 50,
    bool showFine = true,
    bool portrait = false,
    double gap = 200,
    double width = 330,
  }) => Speedometer(
    speed: ms(kmh),
    limit: limit,
    over: limit != null && kmh > limit,
    showFine: showFine,
    portrait: portrait,
    gap: gap,
    width: width,
  );

  group('the fine in the LED display', () {
    testWidgets(
      'nothing under the limit, without a limit or when switched off',
      (tester) async {
        for (final m in [
          meter(50),
          meter(90, limit: null),
          meter(90, showFine: false),
        ]) {
          await tester.pumpWidget(app(m));
          expect(lit('€'), findsNothing);
          expect(lit('P'), findsNothing);
        }
      },
    );

    testWidgets(
      'over the limit amount, points and ban show, in red with a ban',
      (tester) async {
        await tester.pumpWidget(
          app(meter(80)),
        ); // 77 - 50 = 27 over: 180 EUR, 1 point
        expect(lit('€'), findsOneWidget);
        expect(lit('P'), findsOneWidget);
        expect(lit('M'), findsNothing);
        expect(
          find.bySemanticsLabel(
            RegExp('180 Euro und 1 Punkt in Flensburg kosten'),
          ),
          findsOneWidget,
        );
        await tester.pumpWidget(
          app(meter(90)),
        ); // 87 - 50 = 37: 260 EUR, 2 P, 1 M
        expect(lit('M'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            RegExp(
              '260 Euro, 2 Punkte in Flensburg und 1 Monat Fahrverbot kosten',
            ),
          ),
          findsOneWidget,
        );
        final numbers = tester
            .widgetList<LedNumber>(find.byType(LedNumber))
            .toList();
        expect(numbers.length, 4); // speed, euro, points, months
        expect(numbers.skip(1).every((n) => n.color == LedMath.red), isTrue);
        // Like the speed, the fine shows its dark "8" behind the digits.
        expect(numbers.every((n) => n.unlit == LedMath.unlit), isTrue);
      },
    );

    testWidgets(
      'only the amount below the point steps, and it counts back when braking',
      (tester) async {
        await tester.pumpWidget(
          app(meter(60)),
        ); // 57 - 50 = 7: 30 EUR, no point
        expect(lit('P'), findsNothing);
        expect(find.bySemanticsLabel(RegExp('30 Euro kosten')), findsOneWidget);
        await tester.pumpWidget(app(meter(90)));
        expect(find.bySemanticsLabel(RegExp('260 Euro')), findsOneWidget);
        await tester.pumpWidget(app(meter(60)));
        expect(find.bySemanticsLabel(RegExp('30 Euro')), findsOneWidget);
        await tester.pumpWidget(app(meter(50)));
        expect(lit('€'), findsNothing);
      },
    );

    testWidgets('under the limit every place is shaded dark, switched off nothing shows', (tester) async {
      await tester.pumpWidget(app(meter(50)));
      for (final u in ['€', 'P', 'M']) {
        expect(any(u), findsOneWidget, reason: u);
        expect(lit(u), findsNothing, reason: u);
      }
      final dark = tester.widgetList<LedNumber>(find.byType(LedNumber)).skip(1).toList();
      expect(dark.length, 3);
      expect(dark.every((n) => n.chars.every((c) => c == ' ') && n.unlit == LedMath.unlit), isTrue);
      await tester.pumpWidget(app(meter(90, showFine: false)));
      expect(any('€'), findsNothing);
      expect(any('P'), findsNothing);
    });

    testWidgets('landscape like portrait: shaded places, points on top, amount below, km/h in front', (tester) async {
      await tester.pumpWidget(app(meter(70, limit: 80, width: 263, gap: 160)));
      expect(any('P'), findsOneWidget);
      expect(any('€'), findsOneWidget);
      final p = tester.getCenter(any('P')).dy, euro = tester.getCenter(any('€')).dy;
      final lamps = tester.getCenter(find.byType(LedLamps)).dy;
      expect(p, lessThan(lamps));
      expect(lamps, lessThan(euro));
      final unit = find.text(Texts.ledUnit);
      expect(tester.getRect(unit).right, lessThanOrEqualTo(tester.getRect(find.byType(LedNumber).first).left));
      expect(tester.takeException(), isNull);
    });

    testWidgets('portrait: points and months on top, lamps between, the amount below; km/h in front of the digits', (tester) async {
      await tester.pumpWidget(app(meter(90, portrait: true, width: 360)));
      final p = tester.getCenter(lit('P')).dy, euro = tester.getCenter(lit('€')).dy;
      final lamps = tester.getCenter(find.byType(LedLamps)).dy;
      expect(p, lessThan(lamps));
      expect(lamps, lessThan(euro));
      final unit = find.text(Texts.ledUnit);
      final speed = find.byType(LedNumber).first;
      expect(tester.getRect(unit).right, lessThanOrEqualTo(tester.getRect(speed).left));
      expect(tester.getCenter(unit).dy, closeTo(tester.getCenter(speed).dy, 2));
    });

    testWidgets('the live region says points and months only, not the amount', (
      tester,
    ) async {
      await tester.pumpWidget(app(meter(90)));
      expect(find.bySemanticsLabel(Texts.fineAnnounce(2, 1)), findsOneWidget);
      await tester.pumpWidget(app(meter(50)));
      expect(find.bySemanticsLabel(Texts.fineAnnounce(2, 1)), findsNothing);
    });

    testWidgets(
      'no overflow in portrait, landscape and compact, with the heaviest fine',
      (tester) async {
        await tester.pumpWidget(app(meter(150, portrait: true, width: 360)));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(app(meter(150, width: 263, gap: 160)));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(app(meter(150, gap: 70)));
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(Speedometer)).height, 66);
        expect(tester.getSize(find.byType(Speedometer)).width, closeTo(172, 1));
      },
    );
  });

  group('the switch "Strafe anzeigen"', () {
    test('is on by default, saved and read again', () {
      expect(const MapViewSettings().showFine, isTrue);
      expect(MapViewSettings.decode(null).showFine, isTrue);
      expect(MapViewSettings.decode('{"showFine":"x"}').showFine, isTrue);
      expect(
        MapViewSettings.decode(const MapViewSettings(showFine: false).encode())
            .showFine,
        isFalse,
      );
      expect(
        const MapViewSettings(showFine: false)
            .copyWith(zoom: MapZoom.far)
            .showFine,
        isFalse,
      );
    });

    testWidgets('sits in the map view sheet and switches', (tester) async {
      MapViewSettings? got;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MapViewPanel(
              settings: const MapViewSettings(),
              onChanged: (s) => got = s,
            ),
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.text(Texts.fineSwitchTitle),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text(Texts.fineSwitchTitle));
      expect(got?.showFine, isFalse);
      expect(find.text(Texts.fineSwitchNote), findsOneWidget);
    });
  });

  group('portrait: the fine never drops out of the flat display (Susi)', () {
    for (final size in [const Size(360, 640), const Size(360, 760), const Size(411, 891)]) {
      testWidgets('$size, 109 km/h at limit 70: amount and points show, digits at least 20 dp', (tester) async {
        final maxHeight = tachoMaxHeight(size.height, size.height < 700 ? 56 : (size.height <= 840 ? 60 : 64));
        final width = size.width - 12 - 12;
        await tester.pumpWidget(app(Speedometer(
            speed: ms(109), limit: 70, over: true, portrait: true, width: width, maxHeight: maxHeight)));
        expect(lit('€'), findsOneWidget);
        expect(lit('P'), findsOneWidget);
        expect(tester.getSize(find.byType(Speedometer)).height, maxHeight);
        final numbers = tester.widgetList<LedNumber>(find.byType(LedNumber)).toList();
        expect(numbers.length, greaterThanOrEqualTo(3));
        for (final n in numbers.skip(1)) {
          expect(tester.getSize(find.byWidget(n)).height, greaterThanOrEqualTo(20 - 0.5));
        }
        final euro = tester.getRect(lit('€'));
        final points = tester.getRect(lit('P'));
        final speed = tester.getRect(find.byWidget(numbers.first));
        expect(euro.overlaps(points), isFalse);
        expect(euro.left, greaterThanOrEqualTo(speed.right));
        expect(points.left, greaterThanOrEqualTo(speed.right));
      });
    }
  });
}
