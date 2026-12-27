import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/services/road_pack.dart';
import 'package:navi/services/street_name.dart';
import 'package:navi/services/way_store.dart';

List<int> _u32(int v) => (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
List<int> _i32(int v) => (ByteData(4)..setInt32(0, v, Endian.little)).buffer.asUint8List();

List<int> _var(int v) {
  final out = <int>[];
  while (v > 127) {
    out.add(v & 127 | 128);
    v >>= 7;
  }
  return out..add(v);
}

int _zig(int v) => v >= 0 ? v * 2 : -v * 2 - 1;

/// One road in the cell 5000_600 (going south-west), one empty cell beside it.
List<int> _pack() {
  final head = zlib.encode(
    utf8.encode(
      jsonEncode({
        'date': '2026-12-22',
        'tags': [
          {'highway': 'primary', 'maxspeed': '70'},
        ],
        'names': ['', 'Teststraße', 'B 1'],
      }),
    ),
  );
  final cell = zlib.encode([
    ..._var(1),
    ..._var(4711),
    ..._var(0),
    ..._var(1),
    ..._var(2),
    ..._var(2),
    ..._var(_zig(5000500)),
    ..._var(_zig(900500)),
    ..._var(_zig(-100)),
    ..._var(_zig(-200)),
    ..._var(1),
    ..._var(4711),
    ..._var(4712),
    ..._var(1),
    ..._var(5000400),
    ..._var(900300),
    ..._var(1),
    ..._var(5000450),
    ..._var(900400),
  ]);
  final empty = zlib.encode([0, 0, 0]);
  return [
    ...ascii.encode('NAVIRD02'),
    ..._u32(head.length),
    ...head,
    ..._u32(2),
    ..._i32(5000),
    ..._i32(600),
    ..._u32(0),
    ..._u32(cell.length),
    ..._i32(5000),
    ..._i32(601),
    ..._u32(cell.length),
    ..._u32(empty.length),
    ...cell,
    ...empty,
  ];
}

class _NoDir implements WayDir {
  int reads = 0;
  @override
  Future<String?> read(String name) async {
    reads++;
    return null;
  }

  @override
  Future<void> write(String name, String text) async {}
  @override
  Future<void> delete(String name) async {}
  @override
  Future<List<(String, int, DateTime)>> list() async => [];
}

void main() {
  late Directory tmp;
  late String path;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('navi_pack');
    path = '${tmp.path}/a.pack';
    File(path).writeAsBytesSync(_pack());
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('reads road, name, limit, turn rule and closed point of a cell', () {
    final p = RoadPack.open(path)!;
    addTearDown(p.close);
    expect(p.date, '2026-12-22');
    final c = p.cell('5000_600')!;
    final w = c.ways.single;
    expect((w.id, w.name, w.ref, w.tags['maxspeed']), (4711, 'Teststraße', 'B 1', '70'));
    expect(w.points.last.latitude, closeTo(50.004, 1e-9));
    expect(w.points.last.longitude, closeTo(9.003, 1e-9));
    expect((c.rules.single.from, c.rules.single.to, c.rules.single.only), (4711, 4712, true));
    expect(c.closed.single.longitude, closeTo(9.004, 1e-9));
    expect(p.cell('5000_601')!.ways, isEmpty);
    expect(p.cell('5000_602'), isNull);
    expect(p.has('4999_600'), isFalse);
  });

  test('the name of the road at a place, null beside it and without a file', () async {
    final p = RoadPack.open(path)!;
    addTearDown(p.close);
    Future<RoadPack?> pack() async => p;
    expect(await streetAt(const LatLng(50.0045, 9.004), pack: pack), 'Teststraße');
    expect(await streetAt(const LatLng(50.0095, 9.004), pack: pack), isNull);
    expect(await streetAt(const LatLng(50.0045, 9.004), pack: () async => null), isNull);
  });

  test('a missing or foreign file is no pack', () {
    expect(RoadPack.open('${tmp.path}/none'), isNull);
    File('${tmp.path}/x').writeAsStringSync('something else entirely');
    expect(RoadPack.open('${tmp.path}/x'), isNull);
  });

  test('the store takes the roads from the pack, also cells without roads, and again after letting go', () async {
    final dir = _NoDir();
    final p = RoadPack.open(path)!;
    addTearDown(p.close);
    final store = WayStore(dir: dir, pack: () async => p);
    const cells = ['5000_600', '5000_601', '5000_602'];
    await store.load(cells);
    expect(store.fetchedAt('5000_600'), isNotNull);
    expect(store.fetchedAt('5000_601'), isNotNull); // known to be empty: no server request
    expect(store.fetchedAt('5000_602'), isNull);
    expect(dir.reads, 1); // only the cell outside
    expect(store.waysIn(cells).single.id, 4711);
    store.release(cells);
    expect(store.waysIn(cells), isEmpty);
    await store.load(cells);
    expect(store.waysIn(cells).single.id, 4711);
  });
}
