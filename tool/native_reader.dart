// The reader of road signs (android/app/src/main/cpp) on this computer, for the tests
// and the measuring tools. It is built with g++ when it has changed.
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:navi/services/sign_reader/camera_frame.dart';
import 'package:navi/services/sign_reader/sign_reader.dart';

typedef _SignsC = Int32 Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Pointer<Double>,
  Int32,
  Pointer<Float>,
  Int32,
);
typedef _Signs = int Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  int,
  int,
  int,
  int,
  int,
  Pointer<Double>,
  int,
  Pointer<Float>,
  int,
);
typedef _SightC = Void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Pointer<Double>,
  Pointer<Float>,
);
typedef _Sight = void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  int,
  int,
  int,
  int,
  int,
  Pointer<Double>,
  Pointer<Float>,
);
typedef _CutC = Void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Float,
  Float,
  Float,
  Pointer<Uint8>,
);
typedef _Cut = void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  int,
  int,
  int,
  int,
  int,
  double,
  double,
  double,
  Pointer<Uint8>,
);

typedef _PlacesC = Int32 Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Pointer<Float>,
  Int32,
);
typedef _Places = int Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  int,
  int,
  int,
  int,
  int,
  Pointer<Float>,
  int,
);
typedef _PatchC = Void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Float,
  Float,
  Float,
  Pointer<Float>,
);
typedef _Patch = void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  int,
  int,
  int,
  int,
  int,
  double,
  double,
  double,
  Pointer<Float>,
);

typedef _PhotoSizeC = Void Function(Int32, Int32, Int32, Pointer<Int32>, Pointer<Int32>);
typedef _PhotoSize = void Function(int, int, int, Pointer<Int32>, Pointer<Int32>);
typedef _PhotoC = Void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Int32,
  Pointer<Double>,
  Pointer<Float>,
  Int32,
  Pointer<Uint8>,
);
typedef _Photo = void Function(
  Pointer<Uint8>,
  Pointer<Uint8>,
  Pointer<Uint8>,
  int,
  int,
  int,
  int,
  int,
  int,
  Pointer<Double>,
  Pointer<Float>,
  int,
  Pointer<Uint8>,
);

const _most = 80;

/// A number of the reader, e.g. the size of a small picture. Not taken from SignPictures:
/// that needs Flutter, and the tools run without it.
int _number(String name) => int.parse(
  RegExp('$name = (\\d+)').firstMatch(File('android/app/src/main/cpp/sign_reader.h').readAsStringSync())![1]!,
);
final _cutSize = _number('kNaviCutWide') * _number('kNaviCutTall') * 4;

/// Numbers per plane of a patch.
const _patch = 32 * 32;

/// Builds the library if needed and gives its path.
String buildReader() {
  final from = [
    for (final d in ['android/app/src/main/cpp', 'tool/native']) ...Directory(d).listSync().whereType<File>(),
  ];
  final sources = [
    for (final f in from)
      if (RegExp(r'sign_(?!jni).*\.cpp$').hasMatch(f.path)) f.path,
  ]..sort();
  final newest = from.map((f) => f.lastModifiedSync()).reduce((a, b) => a.isAfter(b) ? a : b);
  final out = '${Directory('.dart_tool/signs').absolute.path}/signs-${newest.millisecondsSinceEpoch}.so';
  if (File(out).existsSync()) return out;
  Directory('.dart_tool/signs').createSync(recursive: true);
  // Under a name of its own first: several tests may build it at once.
  final mine = '$out.$pid';
  final r = Process.runSync('g++', ['-std=c++17', '-O3', '-ffast-math', '-shared', '-fPIC', '-o', mine, ...sources]);
  if (r.exitCode != 0) throw StateError('g++: ${r.stderr}');
  File(mine).renameSync(out);
  return out;
}

class NativeReader {
  final _Signs _signs;
  final _Sight _sight;
  final _Cut _cutOf;
  final _PhotoSize _photoSize;
  final _Photo _photoOf;
  final _Places _places;
  final _Patch _patchOf;
  final Pointer<Void> Function(int) _take;
  final void Function(Pointer<Void>) _give;

  NativeReader._(DynamicLibrary lib, DynamicLibrary c)
    : _signs = lib.lookupFunction<_SignsC, _Signs>('navi_signs'),
      _sight = lib.lookupFunction<_SightC, _Sight>('navi_sight'),
      _cutOf = lib.lookupFunction<_CutC, _Cut>('navi_cut'),
      _photoSize = lib.lookupFunction<_PhotoSizeC, _PhotoSize>('navi_photo_size'),
      _photoOf = lib.lookupFunction<_PhotoC, _Photo>('navi_photo'),
      _places = lib.lookupFunction<_PlacesC, _Places>('navi_places'),
      _patchOf = lib.lookupFunction<_PatchC, _Patch>('navi_patch'),
      _take = c.lookupFunction<Pointer<Void> Function(Size), Pointer<Void> Function(int)>('malloc'),
      _give = c.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('free');

  factory NativeReader() => NativeReader._(DynamicLibrary.open(buildReader()), DynamicLibrary.process());

  /// Looks for signs in the whole picture, or with [arch] (the numbers of SignArch) only there.
  List<SignLook> look(CameraFrame f, {bool all = true, List<double>? arch}) => _with(f, arch, (y, u, v, where) {
    final out = _take(_most * 9 * 4).cast<Float>();
    final n = _signs(
      y,
      u,
      v,
      f.yStride,
      f.uvStride,
      f.uvPixelStride,
      f.width,
      f.height,
      f.rotation, //
      where,
      all ? 1 : 0,
      out,
      _most,
    );
    final looks = looksFrom(Float32List.fromList(out.asTypedList(n * 9)));
    _give(out.cast());
    return looks;
  });

  /// The small upright picture (RGBA) of the sign at [at] with its plate.
  Uint8List cut(CameraFrame f, SignSpot at) => _with(f, null, (y, u, v, _) {
    final size = _cutSize, out = _take(size).cast<Uint8>();
    _cutOf(
      y,
      u,
      v,
      f.yStride,
      f.uvStride,
      f.uvPixelStride,
      f.width,
      f.height,
      f.rotation,
      at.x,
      at.y,
      at.radius,
      out, //
    );
    final bytes = Uint8List.fromList(out.asTypedList(size));
    _give(out.cast());
    return bytes;
  });

  /// The upright whole photo (NV21), the road in coarse squares, the signs [at] left clear.
  ({int wide, int tall, Uint8List bytes}) photo(
    CameraFrame f, {
    required List<double> arch,
    List<SignSpot> at = const [],
  }) => _with(f, arch, (y, u, v, where) {
    final size = _take(8).cast<Int32>();
    _photoSize(f.width, f.height, f.rotation, size, size + 1);
    final wide = size[0], tall = size[1], bytes = wide * tall * 3 ~/ 2;
    final out = _take(bytes).cast<Uint8>(), looks = _take((at.length + 1) * 9 * 4).cast<Float>();
    for (final (i, s) in at.indexed) {
      for (final (k, n) in [s.x, s.y, s.radius, 5.0, 1.0, 1.0, 1.0, -1.0, 0.0].indexed) {
        looks[i * 9 + k] = n;
      }
    }
    _photoOf(
      y,
      u,
      v,
      f.yStride,
      f.uvStride,
      f.uvPixelStride,
      f.width,
      f.height,
      f.rotation,
      where,
      looks,
      at.length,
      out,
    );
    final r = (wide: wide, tall: tall, bytes: Uint8List.fromList(out.asTypedList(bytes)));
    _give(out.cast());
    _give(looks.cast());
    _give(size.cast());
    return r;
  });

  /// How bright (0 to 255), how sharp (0 to 1) and how grainy the picture is.
  ({double light, double sharp, double grain}) sight(CameraFrame f, {List<double>? arch}) =>
      _with(f, arch, (y, _, v, where) {
        final out = _take(12).cast<Float>();
        _sight(y, v, f.yStride, f.uvStride, f.uvPixelStride, f.width, f.height, f.rotation, where, out);
        final r = (light: out[0], sharp: out[1], grain: out[2]);
        _give(out.cast());
        return r;
      });

  /// The places in an upright picture that may be a limit, or with [shapes] another sign.
  List<SignSpot> places(CameraFrame f, {required bool shapes}) => _with(f, null, (y, u, v, _) {
    final out = _take(400 * 3 * 4).cast<Float>();
    final n = _places(
      y,
      u,
      v,
      f.yStride,
      f.uvStride,
      f.uvPixelStride,
      f.width,
      f.height,
      shapes ? 1 : 0,
      out,
      400, //
    );
    final spots = [for (var i = 0; i < n * 3; i += 3) SignSpot(out[i], out[i + 1], out[i + 2])];
    _give(out.cast());
    return spots;
  });

  /// What the net for the limits, or with [shape] the other one, sees of the place [at].
  Uint8List patch(CameraFrame f, SignSpot at, {required bool shape}) => _with(f, null, (y, u, v, _) {
    final size = _patch * (shape ? 3 : 2), out = _take(size * 4).cast<Float>();
    _patchOf(
      y,
      u,
      v,
      f.yStride,
      f.uvStride,
      f.uvPixelStride,
      f.width,
      f.height,
      shape ? 1 : 0,
      at.x,
      at.y,
      at.radius,
      out, //
    );
    final bytes = Uint8List.fromList([for (var i = 0; i < size; i++) (out[i] * 255).round()]);
    _give(out.cast());
    return bytes;
  });

  T _with<T>(
    CameraFrame f,
    List<double>? arch,
    T Function(Pointer<Uint8>, Pointer<Uint8>, Pointer<Uint8>, Pointer<Double>) use,
  ) {
    // One byte more: the reader may look at the value beside the last one.
    final all = _take(f.y.length + f.u.length + f.v.length + 16).cast<Uint8>();
    final y = all, u = y + f.y.length, v = u + f.u.length;
    final where = arch == null ? nullptr : _take(arch.length * 8).cast<Double>();
    if (arch != null) where.asTypedList(arch.length).setAll(0, arch);
    y.asTypedList(f.y.length).setAll(0, f.y);
    u.asTypedList(f.u.length).setAll(0, f.u);
    v.asTypedList(f.v.length).setAll(0, f.v);
    try {
      return use(y, u, v, where);
    } finally {
      _give(all.cast());
      if (arch != null) _give(where.cast());
    }
  }
}
