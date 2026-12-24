import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

/// The map pictures. A tile that cannot be loaded (dead spot) is replaced by
/// an enlarged part of a coarser tile that the cache holds from earlier (up to
/// two zoom levels up; more would be a blur in huge letters), and tiles that failed are asked for again by
/// themselves, slowly, while the map is shown. Nothing is loaded in advance:
/// only what the screen shows is ever asked for, as the OpenStreetMap tile
/// policy requires; the cache is the one flutter_map keeps by the server's
/// caching headers.
class MapTiles {
  /// The one map of the app (made at first use; tests put their own, or null).
  static MapTiles? _shared;
  static MapTiles get shared => _shared ??= MapTiles();
  static set shared(MapTiles? tiles) => _shared = tiles;

  /// How long to wait before asking again for failed tiles (the last stays).
  final List<Duration> waits;
  /// True while the map is coarse or empty because there is no network.
  static final ValueNotifier<bool> missing = ValueNotifier(false);

  /// So long after asking again without a failure the map counts as whole.
  static const wholeAfter = Duration(seconds: 10);
  Timer? _whole;
  final StreamController<void> _reset = StreamController<void>.broadcast();
  Timer? _timer;
  int _step = 0;

  late final TileProvider provider;

  MapTiles({
    MapCachingProvider? cache,
    http.Client? client,
    this.waits = const [Duration(seconds: 15), Duration(seconds: 30), Duration(seconds: 60)],
  }) {
    final cachePort = cache ?? BuiltInMapCachingProvider.getOrCreateInstance();
    provider = CoarseTileProvider(
      cache: cachePort,
      inner: NetworkTileProvider(cachingProvider: cachePort, httpClient: client),
      onFailed: _failed,
      onLoaded: () => _step = 0,
    );
  }

  /// Tells the tile layer to load the failed tiles again.
  Stream<void> get reset => _reset.stream;

  void _failed(Object error) {
    // An answer of the server, even a bad one, is no dead spot.
    if (error is! NetworkImageLoadException) {
      _whole?.cancel();
      missing.value = true;
    }
    if (_timer != null) return;
    final wait = waits[_step < waits.length ? _step : waits.length - 1];
    _step++;
    _timer = Timer(wait, () {
      _timer = null;
      _reset.add(null);
      _whole?.cancel();
      _whole = Timer(wholeAfter, () => missing.value = false);
    });
  }

  @visibleForTesting
  bool get retrying => _timer != null;

  void dispose() {
    _timer?.cancel();
    _whole?.cancel();
    _reset.close();
  }
}

/// Network tiles with a replacement from coarser cached tiles.
class CoarseTileProvider extends TileProvider {
  static const _levels = 2;

  final MapCachingProvider cache;
  final NetworkTileProvider inner;
  final void Function(Object error) onFailed;
  final void Function() onLoaded;

  CoarseTileProvider({
    required this.cache,
    required this.inner,
    required this.onFailed,
    required this.onLoaded,
  });

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    inner.headers.addAll(headers); // the user agent the tile layer set
    final primary = inner.getImageWithCancelLoadingSupport(
        coordinates, options, Completer<void>().future);
    return _CoarseImage(
      url: getTileUrl(coordinates, options),
      primary: primary,
      parents: [
        for (var k = 1; k <= _levels && coordinates.z - k >= 0; k++)
          (
            k,
            getTileUrl(
                TileCoordinates(coordinates.x >> k, coordinates.y >> k, coordinates.z - k), options),
          ),
      ],
      column: coordinates.x,
      row: coordinates.y,
      size: options.tileDimension,
      cache: cache,
      onFailed: onFailed,
      onLoaded: onLoaded,
    );
  }
}

class _CoarseImage extends ImageProvider<_CoarseImage> {
  final String url;
  final ImageProvider primary;
  final List<(int, String)> parents;
  final int column, row, size;
  final MapCachingProvider cache;
  final void Function(Object error) onFailed;
  final void Function() onLoaded;

  const _CoarseImage({
    required this.url,
    required this.primary,
    required this.parents,
    required this.column,
    required this.row,
    required this.size,
    required this.cache,
    required this.onFailed,
    required this.onLoaded,
  });

  @override
  Future<_CoarseImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  bool operator ==(Object other) => other is _CoarseImage && other.url == url;

  @override
  int get hashCode => url.hashCode;

  @override
  ImageStreamCompleter loadImage(_CoarseImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load(key));

  Future<ImageInfo> _load(_CoarseImage key) async {
    final stream = primary.resolve(ImageConfiguration.empty);
    final done = Completer<ImageInfo>();
    final listener = ImageStreamListener(
      (info, _) {
        if (!done.isCompleted) done.complete(info.clone());
      },
      onError: (error, stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      },
    );
    stream.addListener(listener);
    try {
      final info = await done.future;
      onLoaded();
      return info;
    } catch (e) {
      onFailed(e);
      // Not kept: when the layer asks again, the network is asked again.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      return await _coarse() ?? await _empty();
    } finally {
      stream.removeListener(listener);
    }
  }

  /// The part of a coarser cached tile that covers this tile, enlarged.
  Future<ImageInfo?> _coarse() async {
    for (final (k, parentUrl) in parents) {
      CachedMapTile? tile;
      try {
        tile = await cache.getTile(parentUrl);
      } catch (_) {
        tile = null;
      }
      if (tile == null) continue;
      try {
        final codec = await ui.instantiateImageCodec(tile.bytes);
        final parent = (await codec.getNextFrame()).image;
        final share = 1 << k;
        final part = parent.width / share;
        final from = ui.Rect.fromLTWH(
            (column & (share - 1)) * part, (row & (share - 1)) * parent.height / share, part, parent.height / share);
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawImageRect(parent, from,
            ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
            ui.Paint()..filterQuality = FilterQuality.medium);
        final image = await recorder.endRecording().toImage(size, size);
        parent.dispose();
        return ImageInfo(image: image);
      } catch (_) {
        continue; // a broken cached tile: try the next coarser one
      }
    }
    return null;
  }

  /// Nothing to show: an empty tile, so the map stays whole and the route
  /// stays visible.
  Future<ImageInfo> _empty() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder);
    return ImageInfo(image: await recorder.endRecording().toImage(size, size));
  }
}
