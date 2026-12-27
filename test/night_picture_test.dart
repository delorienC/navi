import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/night_picture.dart';
import 'package:navi/services/own_map/land_pack.dart';
import 'package:navi/services/own_map/map_palette.dart';

/// [colours] side by side as a picture of the map server, seen at night.
Future<List<Color>> _atNight(List<Color> colours) async {
  final recorder = PictureRecorder(), canvas = Canvas(recorder);
  for (final (i, c) in colours.indexed) {
    canvas.drawRect(Rect.fromLTWH(i * 10, 0, 10, 10), Paint()..color = c);
  }
  final day = await recorder.endRecording().toImage(colours.length * 10, 10);
  final image = await nightPicture(day);
  final data = (await image.toByteData())!;
  return [
    for (var i = 0; i < colours.length; i++)
      Color.fromARGB(
        255,
        data.getUint8((5 * image.width + i * 10 + 5) * 4),
        data.getUint8((5 * image.width + i * 10 + 5) * 4 + 1),
        data.getUint8((5 * image.width + i * 10 + 5) * 4 + 2),
      ),
  ];
}

void main() {
  const day = MapPalette.day, night = MapPalette.night;

  testWidgets('a network picture at night: light roads and letters on dark ground', (tester) async {
    await tester.runAsync(() async {
      final [ground, built, road, letters, water, forest, meadow, primary, motorway, greyLetters] = await _atNight([
        day.ground, day.areas[MapKind.built]!, day.roads[MapKind.street]!.$1, //
        const Color(0xFF000000), day.areas[MapKind.water]!, day.areas[MapKind.forest]!,
        const Color(0xFFCDEBB0), day.roads[MapKind.primary]!.$1, day.roads[MapKind.motorway]!.$1,
        const Color(0xFF777777),
      ]);
      double light(Color c) => c.computeLuminance();
      expect(light(road), greaterThan(light(ground) * 2));
      expect(light(road), greaterThan(light(built) * 2));
      expect(light(letters), greaterThan(light(road) * 3), reason: 'names on streets');
      expect(light(greyLetters), greaterThan(light(built) * 5), reason: 'names of districts are grey');
      expect(letters.g, lessThan(0.75), reason: 'nothing dazzles');
      expect(water.b, greaterThan(water.r + 0.03), reason: 'water is blue');
      for (final c in [forest, meadow]) {
        expect(c.g, greaterThan(c.r), reason: 'green stays green');
        expect(c.g, greaterThan(c.b));
        expect(light(c), lessThan(light(road) / 2));
      }
      for (final c in [primary, motorway, greyLetters]) {
        expect(light(c), greaterThan(light(forest) * 2));
      }
    });
  });

  test('on the own map every bigger road is lighter, and none is blue or red', () {
    final roads = [
      for (final k in [
        MapKind.service, MapKind.street, MapKind.tertiary, MapKind.secondary, //
        MapKind.primary, MapKind.trunk, MapKind.motorway,
      ])
        night.roads[k]!.$1,
    ];
    var last = night.areas.values.map((c) => c.computeLuminance()).reduce((a, b) => a > b ? a : b);
    for (final c in roads) {
      expect(c.computeLuminance(), greaterThan(last));
      last = c.computeLuminance();
    }
    for (final c in roads.skip(3)) {
      expect(c.b, lessThan(c.g));
      expect(c.r - c.g, lessThan(0.12));
    }
    expect(day.areas.keys, night.areas.keys);
    expect(day.roads.keys, night.roads.keys);
  });
}
