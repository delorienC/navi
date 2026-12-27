import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:navi/services/own_map/clip.dart';
import 'package:navi/services/own_map/land_pack.dart';
import 'package:navi/services/own_map/map_labels.dart';
import 'package:navi/services/own_map/own_map.dart';
import 'package:navi/services/own_map/scene_maker.dart';

import 'support/land_writer.dart';
import 'support/pack_writer.dart';

/// The tile of zoom [z] that holds the middle of the road pack of the tests.
(int, int) _middle(int z) {
  final p = at(0, 0), n = 1 << z, r = p.latitude * math.pi / 180;
  return (
    ((p.longitude + 180) / 360 * n).floor(),
    ((1 - math.log(math.tan(r) + 1 / math.cos(r)) / math.pi) / 2 * n).floor(),
  );
}

void main() {
  late Directory tmp;
  late String land;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('navi_own');
    land = '${tmp.path}/a.land';
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  const all = 4096;
  const wholeTile = [(0, 0), (all, 0), (all, all), (0, all)];

  SceneMaker maker(List<String> lands, [List<String> roads = const []]) {
    final m = SceneMaker.open(lands, roads);
    addTearDown(m.close);
    return m;
  }

  test('reads the tile asked for, with names and steps in all directions', () {
    writeLand(land, {
      (9, 5, 7): (
        [
          (
            river,
            'Mühlbach',
            [
              [(-48, 300), (20, -9), (4100, 4000)],
            ],
          ),
        ],
        [(PlaceKind.town, 'Weil', 200, 4095)],
      ),
      (12, 5, 7): ([], [(PlaceKind.hamlet, 'Hof', 0, 0)]),
    });
    final pack = LandPack.open(land)!;
    addTearDown(pack.close);
    final tile = pack.tile(9, 5, 7)!;
    expect((tile.shapes.single.kind, tile.shapes.single.name), (MapKind.river, 'Mühlbach'));
    expect(tile.shapes.single.lines.single, [-48, 300, 20, -9, 4100, 4000]);
    expect(tile.places.single, (kind: PlaceKind.town, name: 'Weil', x: 200, y: 4095));
    expect(pack.tile(12, 5, 7)!.places.single.name, 'Hof');
    expect(pack.tile(9, 5, 8), isNull);
  });

  test('a cut off or foreign file is refused', () {
    writeLand(land, {(9, 5, 7): ([], [])});
    final bytes = File(land).readAsBytesSync();
    File(land).writeAsBytesSync(bytes.sublist(0, 40));
    expect(LandPack.open(land), isNull);
    File(land).writeAsStringSync('something else entirely');
    expect(LandPack.open(land), isNull);
    expect(LandPack.open('${tmp.path}/none'), isNull);
  });

  test('an area round the whole tile still fills it when it is cut', () {
    final cut = clipArea(Float32List.fromList([-900, -900, 900, -900, 900, 900, -900, 900]), 256);
    final xs = [for (var i = 0; i < cut.length; i += 2) cut[i]];
    expect((xs.reduce(math.min), xs.reduce(math.max)), (-clipMargin, 256 + clipMargin));
  });

  test('a line that leaves the tile and comes back is two lines, not a short cut', () {
    final parts = clipLine(Float32List.fromList([10, 10, 100, -100, 200, -900, 300, -900, 200, -100, 200, 10]), 256);
    expect(parts, hasLength(2));
  });

  test('from a tile of the file any nearer one can be drawn; without a file there is none', () {
    writeLand(land, {
      (12, 100, 200): (
        [
          (water, 'See', [wholeTile]),
        ],
        [],
      ),
    });
    final m = maker([land]);
    final near = m.make(15, 807, 1607)!; // the bottom right eighth
    expect(near.shapes.single.kind, MapKind.water);
    final p = near.shapes.single.points;
    expect((p.reduce(math.min), p.reduce(math.max)), (-clipMargin, 256), reason: 'the lake ends with the tile');
    expect(m.make(15, 808, 1607), isNull);
  });

  test('near by every road is there, from the road file, with its name', () {
    final roads = '${tmp.path}/a.roads';
    writePack(roads, const [
      TestWay(1, [(0, -900), (0, 900)], tags: {'highway': 'residential'}, name: 'Weg'),
      TestWay(2, [(-900, 0), (900, 0)], tags: {'highway': 'primary'}),
    ]);
    final (x, y) = _middle(16);
    final scene = maker([], [roads]).make(16, x, y)!;
    expect([for (final s in scene.shapes) s.kind], [MapKind.street, MapKind.primary]);
    // Seen from the tiles beside it the name stands in one place only.
    final m = maker([], [roads]);
    final places = <int>{
      for (var i = -2; i <= 2; i++)
        for (final l in m.make(16, x + i, y)?.labels ?? const <MapLabel>[])
          if (l.text == 'Weg') ((x + i) * 256 + l.x).round(),
    };
    expect(places, hasLength(1));
  });

  test('two names that would touch: the more important one, on both sides of a seam', () {
    MapLabel city(double x) => MapLabel(LabelKind.city, 'Großstadt', x, 100, 18, 100);
    MapLabel village(double x) => MapLabel(LabelKind.village, 'Dorf', x, 104, 12, 60);
    for (final left in [0.0, 256.0]) {
      final chosen = chooseLabels([village(300 - left), city(250 - left)]);
      expect([for (final l in chosen) l.text], ['Großstadt']);
    }
  });

  testWidgets('an area on a border, in the files of both states, is drawn, and its hole is not', (t) async {
    await t.runAsync(() async {
      final other = '${tmp.path}/b.land';
      const hole = [(1000, 1000), (1000, 3000), (3000, 3000), (3000, 1000)]; // the other way round
      for (final path in [land, other]) {
        writeLand(path, {
          (12, 100, 200): (
            [
              (water, '', [wholeTile, hole]),
            ],
            [],
          ),
        });
      }
      final map = OwnMap(files: () async => ([land, other], const <String>[]));
      final data = (await (await map.tile(12, 100, 200))!.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      bool blue(int x, int y) {
        final i = (y * OwnMap.pixels + x) * 4;
        return data.getUint8(i + 2) > data.getUint8(i) + 20;
      }

      expect((blue(20, 20), blue(256, 256)), (true, false));
      await map.refresh();
    });
  });

  testWidgets('draws the tile, once, and anew when the files have changed', (t) async {
    await t.runAsync(() async {
      var files = <String>[];
      final map = OwnMap(files: () async => (files, const <String>[]));
      expect(await map.tile(12, 100, 200), isNull);
      writeLand(land, {
        (12, 100, 200): (
          [
            (water, '', [wholeTile]),
          ],
          [],
        ),
      });
      files = [land];
      expect(await map.tile(12, 100, 200), isNull, reason: 'nobody has told it yet');
      await map.refresh();
      final image = (await map.tile(12, 100, 200))!;
      expect((image.width, image.height), (OwnMap.pixels, OwnMap.pixels));
      final color = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      expect(color.getUint8(2), greaterThan(color.getUint8(0)), reason: 'water is blue');
      image.dispose();
      // The caller's copy is gone, the kept one is not.
      final two = await Future.wait([map.tile(12, 100, 200), map.tile(12, 100, 201)]);
      expect([for (final i in two) i?.width], [OwnMap.pixels, null]);
      await map.refresh();
    });
  });
}
