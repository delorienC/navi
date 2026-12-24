import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navi/services/api_config.dart';
import 'package:navi/services/map_tiles.dart';

class _Cache implements MapCachingProvider {
  final Map<String, Uint8List> tiles = {};
  final asked = <String>[];

  @override
  bool get isSupported => true;

  @override
  Future<CachedMapTile?> getTile(String url) async {
    asked.add(url);
    final bytes = tiles[url];
    return bytes == null
        ? null
        : (
            bytes: bytes,
            metadata: CachedMapTileMetadata(
              staleAt: DateTime(2000), // long out of date: still better than nothing
              lastModified: null,
              etag: null,
            ),
          );
  }

  @override
  Future<void> putTile({
    required String url,
    required CachedMapTileMetadata metadata,
    Uint8List? bytes,
  }) async {}
}

/// A 256 x 256 picture with four colours: red top left, green top right,
/// blue bottom left, yellow bottom right.
Future<Uint8List> _quarters() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  void box(double x, double y, int color) =>
      canvas.drawRect(ui.Rect.fromLTWH(x, y, 128, 128), ui.Paint()..color = ui.Color(color));
  box(0, 0, 0xFFFF0000);
  box(128, 0, 0xFF00FF00);
  box(0, 128, 0xFF0000FF);
  box(128, 128, 0xFFFFFF00);
  final image = await recorder.endRecording().toImage(256, 256);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<int> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData())!;
  final i = (y * image.width + x) * 4;
  return (data.getUint8(i + 3) << 24) |
      (data.getUint8(i) << 16) |
      (data.getUint8(i + 1) << 8) |
      data.getUint8(i + 2);
}

void main() {
  late _Cache cache;
  late int failed, loaded;
  late TileLayer layer;
  late Uint8List quarters;
  late bool online;
  late Uint8List networkTile;

  setUp(() {
    PaintingBinding.instance.imageCache.clear();
    cache = _Cache();
    failed = loaded = 0;
    online = false;
    layer = TileLayer(urlTemplate: ApiConfig.tileUrl, userAgentPackageName: ApiConfig.packageName);
  });

  CoarseTileProvider provider() => CoarseTileProvider(
        cache: cache,
        inner: NetworkTileProvider(
          cachingProvider: cache,
          httpClient: MockClient((r) async {
            if (!online) throw const SocketException('no network');
            return http.Response.bytes(networkTile, 200);
          }),
        ),
        onFailed: (_) => failed++,
        onLoaded: () => loaded++,
      );

  Future<ui.Image> tile(CoarseTileProvider p, int z, int x, int y) async {
    final stream = p.getImage(TileCoordinates(x, y, z), layer).resolve(ImageConfiguration.empty);
    final done = Completer<ui.Image>();
    stream.addListener(ImageStreamListener((info, _) => done.complete(info.image),
        onError: (e, s) => done.completeError(e, s)));
    return done.future;
  }

  String url(int z, int x, int y) => 'https://tile.openstreetmap.org/$z/$x/$y.png';

  testWidgets('a missing tile is the enlarged quarter of the coarser cached tile', (t) async {
    await t.runAsync(() async {
      quarters = await _quarters();
      networkTile = quarters;
      cache.tiles[url(3, 1, 0)] = quarters;
      // tile 4/3/1 is the bottom right quarter of 3/1/0: yellow
      final image = await tile(provider(), 4, 3, 1);
      expect(image.width, 256);
      expect(await _pixel(image, 20, 20), 0xFFFFFF00);
      expect(await _pixel(image, 240, 240), 0xFFFFFF00);
      expect(failed, 1);
      // tile 4/2/0 is the top left quarter: red
      expect(await _pixel(await tile(provider(), 4, 2, 0), 128, 128), 0xFFFF0000);
      // tile 4/3/0 is the top right: green; 4/2/1 bottom left: blue
      expect(await _pixel(await tile(provider(), 4, 3, 0), 128, 128), 0xFF00FF00);
      expect(await _pixel(await tile(provider(), 4, 2, 1), 128, 128), 0xFF0000FF);
    });
  });

  testWidgets('a tile two levels up is enlarged four times', (t) async {
    await t.runAsync(() async {
      quarters = await _quarters();
      cache.tiles[url(2, 0, 0)] = quarters; // only the grandparent is known
      // 4/3/3 lies in the bottom right of 2/0/0 (x 3 >> 2 = 0): quarter of the
      // quarter: the yellow quarter of 3/1/1, which is the bottom right of 2/0/0
      final image = await tile(provider(), 4, 3, 3);
      expect(await _pixel(image, 128, 128), 0xFFFFFF00);
    });
  });

  testWidgets('more than two levels up is not shown: only a blur in huge letters', (t) async {
    await t.runAsync(() async {
      cache.tiles[url(1, 0, 0)] = await _quarters();
      expect(await _pixel(await tile(provider(), 4, 3, 3), 128, 128), 0x00000000);
    });
  });

  testWidgets('a dead spot is noticed and over when asking again brings no failure', (t) async {
    final tiles = MapTiles(cache: _Cache());
    final p = tiles.provider as CoarseTileProvider;
    addTearDown(tiles.dispose);
    addTearDown(() => MapTiles.missing.value = false);
    p.onFailed(NetworkImageLoadException(statusCode: 404, uri: Uri.parse('https://example.org')));
    expect(MapTiles.missing.value, isFalse, reason: 'the server answered');
    p.onFailed(const SocketException('no network'));
    expect(MapTiles.missing.value, isTrue);
    await t.pump(const Duration(seconds: 15)); // asked again
    p.onFailed(const SocketException('no network'));
    await t.pump(const Duration(seconds: 12));
    expect(MapTiles.missing.value, isTrue);
    await t.pump(const Duration(seconds: 18)); // asked again, nothing fails
    await t.pump(MapTiles.wholeAfter);
    expect(MapTiles.missing.value, isFalse);
  });

  testWidgets('with nothing in the cache the tile is empty, not an error', (t) async {
    await t.runAsync(() async {
      final image = await tile(provider(), 6, 10, 10);
      expect(image.width, 256);
      expect(await _pixel(image, 100, 100), 0x00000000);
      expect(failed, 1);
    });
  });

  testWidgets('a tile that loads is shown as it is and tells so', (t) async {
    await t.runAsync(() async {
      quarters = await _quarters();
      networkTile = quarters;
      online = true;
      final image = await tile(provider(), 4, 3, 1);
      expect(await _pixel(image, 20, 20), 0xFFFF0000); // the real tile, not a quarter
      expect(failed, 0);
      expect(loaded, 1);
    });
  });

  testWidgets('asks again for the same tile after a failure, not from memory', (t) async {
    await t.runAsync(() async {
      quarters = await _quarters();
      networkTile = quarters;
      cache.tiles[url(3, 0, 0)] = quarters;
      final p = provider();
      expect(await _pixel(await tile(p, 4, 1, 1), 20, 20), 0xFFFFFF00);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      online = true;
      expect(await _pixel(await tile(p, 4, 1, 1), 20, 20), 0xFFFF0000);
    });
  });

  group('failed tiles are asked for again by themselves', () {
    testWidgets('slowly: after 15, 30, then every 60 seconds, and only while they fail', (t) async {
      final tiles = MapTiles(
        cache: _Cache(),
        waits: const [Duration(milliseconds: 20), Duration(milliseconds: 40)],
      );
      addTearDown(tiles.dispose);
      var resets = 0;
      tiles.reset.listen((_) => resets++);
      await t.runAsync(() async {
        (tiles.provider as CoarseTileProvider).onFailed(const SocketException('no network'));
        (tiles.provider as CoarseTileProvider).onFailed(const SocketException('no network')); // one wait, not two
        expect(tiles.retrying, isTrue);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(resets, 1);
        expect(tiles.retrying, isFalse); // nothing failed since: stays quiet
        await Future<void>.delayed(const Duration(milliseconds: 60));
        expect(resets, 1);
        (tiles.provider as CoarseTileProvider).onFailed(const SocketException('no network')); // fails again: the longer wait
        await Future<void>.delayed(const Duration(milliseconds: 25));
        expect(resets, 1);
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(resets, 2);
        (tiles.provider as CoarseTileProvider).onLoaded(); // network is back: short wait again
        (tiles.provider as CoarseTileProvider).onFailed(const SocketException('no network'));
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(resets, 3);
      });
    });
  });

  test('the default waits are patient, as the tile policy asks', () {
    final tiles = MapTiles(cache: _Cache());
    addTearDown(tiles.dispose);
    expect(tiles.waits.first, const Duration(seconds: 15));
    expect(tiles.waits.last, greaterThanOrEqualTo(const Duration(seconds: 60)));
  });
}
