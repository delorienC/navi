import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;

import 'night_picture.dart';
import 'own_map/own_map.dart';

/// The map pictures. A tile that cannot be loaded (dead spot), or not soon, is
/// drawn on the phone from the loaded states ([OwnMap]); without them it is
/// replaced by an enlarged part of a coarser tile that the cache holds from earlier (up to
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

  /// True from a tile that failed without an answer until one is loaded.
  static bool offline = false;

  /// So long after asking again without a failure the map counts as whole.
  static const wholeAfter = Duration(seconds: 10);
  Timer? _whole;
  final StreamController<void> _reset = StreamController<void>.broadcast();
  Timer? _timer;
  int _step = 0;

  /// The pictures for the day and those for the night.
  late final TileProvider provider, nightProvider;

  MapTiles({
    MapCachingProvider? cache,
    http.Client? client,
    this.waits = const [Duration(seconds: 15), Duration(seconds: 30), Duration(seconds: 60)],
    OwnTile? own,
  }) {
    final cachePort = cache ?? BuiltInMapCachingProvider.getOrCreateInstance();
    final inner = NetworkTileProvider(cachingProvider: cachePort, httpClient: client);
    CoarseTileProvider make({required bool night}) => CoarseTileProvider(
      cache: cachePort,
      inner: inner,
      onFailed: _failed,
      onLoaded: () {
        _step = 0;
        offline = false;
      },
      own: own ?? (z, x, y) => OwnMap.instance.tile(z, x, y, night: night),
      night: night,
    );
    provider = make(night: false);
    nightProvider = make(night: true);
  }

  /// Tells the tile layer to load the failed tiles again.
  Stream<void> get reset => _reset.stream;

  void _failed(Object error, {required bool drawn}) {
    // An answer of the server, even a bad one, is no dead spot; and a tile
    // drawn on the phone is a whole one.
    if (error is! NetworkImageLoadException) offline = true;
    if (error is! NetworkImageLoadException && !drawn) {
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

/// Draws a tile on the phone; null if the phone does not know the place.
typedef OwnTile = Future<ui.Image?> Function(int zoom, int x, int y);
typedef TileFailed = void Function(Object error, {required bool drawn});

/// Network tiles with a replacement drawn on the phone or from coarser cached
/// tiles.
class CoarseTileProvider extends TileProvider {
  static const _levels = 2;

  /// With a poor network a tile can take very long: after this time the own
  /// one is shown until it comes.
  /// Null: never (widget tests, whose tiles never come).
  static Duration? patience = const Duration(milliseconds: 1500);

  final MapCachingProvider cache;
  final NetworkTileProvider inner;
  final TileFailed onFailed;
  final void Function() onLoaded;
  final OwnTile? own;

  /// Pictures from the network are turned into dark ones; [own] draws dark
  /// ones itself.
  final bool night;

  CoarseTileProvider({
    required this.cache,
    required this.inner,
    required this.onFailed,
    required this.onLoaded,
    this.own,
    this.night = false,
  });

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    inner.headers.addAll(headers); // the user agent the tile layer set
    final primary = inner.getImageWithCancelLoadingSupport(coordinates, options, Completer<void>().future);
    return _CoarseImage(
      url: getTileUrl(coordinates, options),
      primary: primary,
      parents: [
        for (var k = 1; k <= _levels && coordinates.z - k >= 0; k++)
          (k, getTileUrl(TileCoordinates(coordinates.x >> k, coordinates.y >> k, coordinates.z - k), options)),
      ],
      zoom: coordinates.z,
      column: coordinates.x,
      row: coordinates.y,
      size: options.tileDimension,
      cache: cache,
      onFailed: onFailed,
      onLoaded: onLoaded,
      own: own,
      night: night,
    );
  }
}

/// Shows a first picture until the real one comes.
class _TwoFrames extends ImageStreamCompleter {
  bool _done = false;

  /// [load] may hand in a picture for the meantime.
  _TwoFrames(Future<ImageInfo> Function(void Function(ImageInfo) meanwhile) load) {
    load((info) => _done ? info.dispose() : setImage(info)).then(
      (info) {
        _done = true;
        setImage(info);
      },
      onError: (Object e, StackTrace s) {
        _done = true;
        reportError(exception: e, stack: s, silent: true);
      },
    );
  }
}

class _CoarseImage extends ImageProvider<_CoarseImage> {
  final String url;
  final ImageProvider primary;
  final List<(int, String)> parents;
  final int zoom, column, row, size;
  final MapCachingProvider cache;
  final TileFailed onFailed;
  final void Function() onLoaded;
  final OwnTile? own;
  final bool night;

  const _CoarseImage({
    required this.url,
    required this.primary,
    required this.parents,
    required this.zoom,
    required this.column,
    required this.row,
    required this.size,
    required this.cache,
    required this.onFailed,
    required this.onLoaded,
    required this.own,
    required this.night,
  });

  @override
  Future<_CoarseImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  bool operator ==(Object other) => other is _CoarseImage && other.url == url && other.night == night;

  @override
  int get hashCode => Object.hash(url, night);

  @override
  ImageStreamCompleter loadImage(_CoarseImage key, ImageDecoderCallback decode) =>
      _TwoFrames((meanwhile) => _load(key, meanwhile));

  Future<ImageInfo?> _own() async {
    try {
      final image = await own?.call(zoom, column, row);
      return image == null ? null : ImageInfo(image: image);
    } catch (_) {
      // no picture of our own: the other sources follow
      return null;
    }
  }

  Future<ImageInfo> _load(_CoarseImage key, void Function(ImageInfo) meanwhile) async {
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
    // Where the network is known to be gone, at once.
    final wait = MapTiles.offline ? Duration.zero : CoarseTileProvider.patience;
    final slow = wait == null
        ? null
        : Timer(wait, () async {
            final drawn = await _own();
            if (drawn == null) return;
            done.isCompleted ? drawn.dispose() : meanwhile(drawn);
          });
    try {
      final info = await done.future;
      onLoaded();
      return await _shaded(info);
    } catch (e) {
      final drawn = await _own();
      onFailed(e, drawn: drawn != null);
      // Not kept: when the layer asks again, the network is asked again.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      if (drawn != null) return drawn;
      final coarse = await _coarse();
      return coarse == null ? await _empty() : await _shaded(coarse);
    } finally {
      slow?.cancel();
      stream.removeListener(listener);
    }
  }

  Future<ImageInfo> _shaded(ImageInfo info) async {
    if (!night) return info;
    final dark = await nightPicture(info.image);
    info.dispose();
    return ImageInfo(image: dark);
  }

  /// The part of a coarser cached tile that covers this tile, enlarged.
  Future<ImageInfo?> _coarse() async {
    for (final (k, parentUrl) in parents) {
      CachedMapTile? tile;
      try {
        tile = await cache.getTile(parentUrl);
      } catch (_) {
        // an unreadable saved tile counts as missing
        tile = null;
      }
      if (tile == null) continue;
      try {
        final codec = await ui.instantiateImageCodec(tile.bytes);
        final parent = (await codec.getNextFrame()).image;
        final share = 1 << k;
        final part = parent.width / share;
        final from = ui.Rect.fromLTWH(
          (column & (share - 1)) * part,
          (row & (share - 1)) * parent.height / share,
          part,
          parent.height / share,
        );
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawImageRect(
          parent,
          from,
          ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
          ui.Paint()..filterQuality = FilterQuality.medium,
        );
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
