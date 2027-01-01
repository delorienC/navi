import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:navi/logic/trip_inputs.dart';
import 'package:navi/services/sign_pictures.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';
import 'package:navi/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/drawn_signs.dart';
import 'support/read_signs.dart';

final _cut = Uint8List(SignPictures.width * SignPictures.height * 4)
  ..fillRange(0, SignPictures.width * SignPictures.height * 4, 200);
const _here = LatLng(50, 10);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;
  late SignPictures pictures;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('pictures');
    pictures = SignPictures(support: () async => tmp);
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Set<String> files() {
    final folder = Directory('${tmp.path}/${SignPictures.folder}');
    return !folder.existsSync() ? {} : {for (final f in folder.listSync()) f.uri.pathSegments.last};
  }

  test('a picture is kept under a name that tells nothing, and read again', () async {
    final name = pictures.save(_cut)!;
    expect(name, matches(RegExp(r'^[0-9a-f]{32}$')));
    final image = (await (await ui.instantiateImageCodec((await pictures.read(name))!)).getNextFrame()).image;
    expect((image.width, image.height), (SignPictures.width, SignPictures.height));
    expect(pictures.save(Uint8List(10)), isNull);
    await pictures.delete(name);
    expect(await pictures.read(name), isNull);
  });

  test('deleted while it is still being written, nothing is left', () async {
    final name = pictures.save(_cut)!;
    await pictures.delete(name);
    expect(files(), isEmpty);
  });

  group('the picture goes with its entry', () {
    TripInputs inputs([DateTime Function()? now]) =>
        TripInputs(storage: StorageService(), pictures: pictures, now: now ?? () => DateTime(2026, 5, 4));
    void add(TripInputs i) => i.add(
      TripKind.asked,
      _here,
      0,
      sign: 70,
      picture: (cut: _cut, photo: Future.value(_cut), box: null, reading: null),
    );

    /// What is on the disk once all that was begun is done.
    Future<Set<String>> left() async {
      await pictures.read('');
      return files();
    }

    final ways = <String, void Function(TripInputs i)>{
      'deleted': (i) => i.drop(i.entries.first.id),
      'changed into something else': (i) =>
          i.put(TripEntry(id: i.entries.first.id, kind: TripKind.limit, at: _here, when: DateTime(2026, 5, 4))),
      'taken back': (i) => i.dropPictures((_) => true),
      'pushed out by 200 others': (i) {
        for (var n = 0; n < 200; n++) {
          i.add(TripKind.unclear, _here, 0);
        }
      },
    };
    for (final MapEntry(key: how, value: way) in ways.entries) {
      test(how, () async {
        final i = inputs();
        await i.loaded;
        add(i);
        final before = i.entries.single;
        expect(await left(), {before.picture, before.photo});
        way(i);
        expect(await left(), isEmpty);
        i.put(before); // "Rückgängig"
        expect(i.entries.firstWhere((e) => e.id == before.id).picture, isNull);
      });
    }

    test('when Navi is opened again after a week', () async {
      var now = DateTime(2026, 5, 4);
      final i = inputs(() => now);
      await i.loaded;
      add(i);
      i.dropOld();
      expect(await left(), hasLength(2));
      now = now.add(const Duration(days: 7));
      i.dropOld();
      expect(await left(), isEmpty);
      expect(i.entries, hasLength(1), reason: 'the question stays');
    });

    test('answered it stays a week, then the entry goes, too', () async {
      var now = DateTime(2026, 5, 4);
      final i = inputs(() => now);
      await i.loaded;
      add(i);
      i.put(i.entries.single.copyWith(checked: true));
      now = now.add(const Duration(days: 6));
      i.dropOld();
      expect(await left(), hasLength(2));
      now = now.add(const Duration(days: 1));
      i.dropOld();
      expect(await left(), isEmpty);
      expect(i.entries, isEmpty);
    });

    test('at the next start: what is too old or belongs to nothing', () async {
      var now = DateTime(2026, 5, 4);
      final first = inputs(() => now);
      await first.loaded;
      add(first);
      now = now.add(const Duration(days: 3));
      add(first);
      pictures.save(_cut); // Navi was closed before its entry was saved
      expect(await left(), hasLength(5));
      now = now.add(const Duration(days: 4));
      final again = inputs(() => now);
      await again.loaded;
      expect([for (final e in again.entries) e.picture != null], [false, true]);
      expect(await left(), {again.entries.last.picture, again.entries.last.photo});
    });
  });

  group('the small picture', () {
    setUpAll(loadPlates);
    (int, int, int) at(Uint8List cut, int x, int y) {
      final i = (y * SignPictures.width + x) * 4;
      return (cut[i], cut[i + 1], cut[i + 2]);
    }

    for (final rotation in [0, 90, 180, 270]) {
      test('is upright and shows the sign above, turned by $rotation', () {
        final f = picture([Placed(limitSign('70'), 160, 80, 60)], rotation: rotation);
        final look = reader.look(f, all: false).reduce((a, b) => a.chance > b.chance ? a : b);
        final cut = reader.cut(f, look.ring);
        // The red ring, 0.9 of the radius from the middle (96, 96), each way.
        for (final (x, y) in [(96 - 58, 96), (96 + 58, 96), (96, 96 - 58), (96, 96 + 58)]) {
          final (r, g, _) = at(cut, x, y);
          expect(r - g, greaterThan(50), reason: '$x, $y');
        }
        final (r, g, _) = at(cut, 96, 260);
        expect((r - g).abs(), lessThan(40), reason: 'below it is the plate or the road');
      });

      test('at the edge and in the corners it stays in the picture, turned by $rotation', () {
        final f = picture(const [], rotation: rotation);
        for (final x in [-5.0, 0.0, f.width - 1.0, f.width + 5.0]) {
          for (final y in [-5.0, 0.0, f.height - 1.0, f.height + 5.0]) {
            for (final radius in [1.0, 40.0, 3000.0]) {
              expect(reader.cut(f, SignSpot(x, y, radius))[3], 255);
            }
          }
        }
      });
    }
  });
}
