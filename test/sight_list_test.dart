import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:navi/logic/info_clock.dart';
import 'package:navi/logic/sight_ahead.dart';
import 'package:navi/route_scenes.dart';
import 'package:navi/texts_scenic.dart';
import 'package:navi/widgets/sight_list.dart';

import 'support/pack_writer.dart';

SightOnWay sight(
  String name,
  double along, {
  SightKind kind = SightKind.castle,
  bool? right,
  bool across = false,
  SightStop? stop,
}) => SightOnWay(kind: kind, name: name, at: at(along, 0), along: along, right: right, across: across, stop: stop);

final rhine = RouteScenes(
  sights: [
    sight('Burg Rheinstein', 5900, right: false, stop: SightStop.pass),
    sight('', 6000, kind: SightKind.view),
    sight('Bacharach', 30200, kind: SightKind.town, stop: SightStop.walk),
    sight('', 41000, kind: SightKind.view, right: false, stop: SightStop.halt),
    sight('Burg Katz', 43400, right: true, across: true, stop: SightStop.pass),
    sight('Schönburg', 47000, right: true),
  ],
);

void main() {
  test('what is said of a place', () {
    expect(
      [for (final s in rhine.toList) '${ScenicTexts.name(s)}: ${ScenicTexts.how(s)}'],
      [
        'Burg Rheinstein: links · im Vorbeifahren zu sehen',
        'Bacharach: parken und laufen',
        'Aussichtspunkt: links · kurzer Halt möglich',
        'Burg Katz: rechts, anderes Ufer · im Vorbeifahren zu sehen',
        'Schönburg: rechts',
      ],
    );
  });

  test('on the drive each is told once, close ahead, the faster the earlier', () {
    final infos = InfoClock();
    String? next(double along, [double speed = 15]) => nextSight(rhine, along, speed, infos)?.name;
    expect(next(5000), isNull);
    expect(next(5000, 50), 'Burg Rheinstein');
    expect(next(5500), 'Burg Rheinstein');
    expect(next(5950), isNull, reason: 'gone by, and the next has no name');
    expect(next(40700), isNull);
    expect(next(46800), isNull, reason: 'not known whether one sees it');
    infos.dispose();
  });

  testWidgets('told once', (tester) async {
    final infos = InfoClock();
    final s = nextSight(rhine, 43000, 15, infos)!;
    infos.seen(sightKey(s));
    expect(nextSight(rhine, 43050, 15, infos), s);
    await tester.pump(const Duration(seconds: 9));
    expect(nextSight(rhine, 43100, 15, infos), isNull);
    infos.dispose();
  });

  for (final (size, scale, dark) in [
    (const Size(411, 915), 1.0, false),
    (const Size(411, 915), 1.0, true),
    (const Size(360, 640), 2.0, false),
    (const Size(800, 360), 1.0, false),
  ]) {
    testWidgets('list $size x$scale dark $dark: fits, a tap shows the place on the map', (tester) async {
      final shots = Platform.environment['NAVI_SHOTS'];
      if (shots != null) {
        await tester.runAsync(() async {
          final dir = '${Platform.environment['HOME']}/.local/share/flutter/bin/cache/artifacts/material_fonts';
          for (final (f, n) in [('Roboto', 'Roboto-Regular.ttf'), ('MaterialIcons', 'MaterialIcons-Regular.otf')]) {
            await (FontLoader(f)..addFont(File('$dir/$n').readAsBytes().then(ByteData.sublistView))).load();
          }
        });
      }
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      LatLng? shown;
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
            fontFamily: shots == null ? null : 'Roboto',
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) =>
                  TextButton(onPressed: () => showSights(context, rhine, (p) => shown = p), child: const Text('auf')),
            ),
          ),
        ),
      );
      await tester.tap(find.text('auf'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (shots != null) {
        await tester.runAsync(() async {
          final image = await (tester.binding.renderViews.first.debugLayer! as OffsetLayer).toImage(Offset.zero & size);
          final b = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$shots/liste_${size.width.toInt()}_${scale}_$dark.png').writeAsBytesSync(b!.buffer.asUint8List());
        });
      }
      await tester.scrollUntilVisible(find.text('Burg Katz'), 100, scrollable: find.byType(Scrollable).last);
      await tester.ensureVisible(find.text('Burg Katz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Burg Katz'));
      await tester.pumpAndSettle();
      expect(shown, at(43400, 0));
      expect(find.byType(SightRow), findsNothing);
    });
  }
}
