import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

/// The small pictures of signs the camera has read, until the driver has checked them.
/// They lie in the app's own folder, are never sent and never written to a log. Their
/// names tell neither place nor time.
class SignPictures {
  /// The size of a picture, as the reader cuts it (kNaviCutWide and kNaviCutTall).
  static const width = 96, height = 144;

  /// Also left out of the move to a new phone, see data_extraction_rules.xml.
  static const folder = 'sign_pictures';

  final Future<Directory> Function() _support;
  SignPictures({Future<Directory> Function()? support}) : _support = support ?? getApplicationSupportDirectory;

  final _random = Random.secure();

  /// One after the other: what is deleted while it is being written goes, too.
  Future<void> _running = Future.value();

  Future<void> _then(Future<void> Function(Directory folder) run) => _running = _running
      .then((_) async => run(Directory('${(await _support()).path}/$folder')))
      .catchError((Object _) {}); // without it the driver still has the map

  /// Keeps [rgba] and gives its name at once; null if it is no such picture.
  String? save(Uint8List rgba) {
    if (rgba.length != width * height * 4) return null;
    final name = [for (var i = 0; i < 4; i++) _random.nextInt(1 << 32).toRadixString(16).padLeft(8, '0')].join();
    unawaited(
      _then((folder) async {
        final png = await _png(rgba);
        await folder.create(recursive: true);
        await File('${folder.path}/$name').writeAsBytes(png);
      }),
    );
    return name;
  }

  static Future<Uint8List> _png(Uint8List rgba) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
    final about = ui.ImageDescriptor.raw(buffer, width: width, height: height, pixelFormat: ui.PixelFormat.rgba8888);
    final codec = await about.instantiateCodec();
    final image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    codec.dispose();
    about.dispose();
    buffer.dispose();
    return png!.buffer.asUint8List();
  }

  Future<Uint8List?> read(String name) async {
    Uint8List? bytes;
    await _then((folder) async => bytes = await File('${folder.path}/$name').readAsBytes());
    return bytes;
  }

  Future<void> delete(String name) => _then((folder) async => File('${folder.path}/$name').delete());

  /// Deletes all but [names]: nothing points at them any more.
  Future<void> keepOnly(Set<String> names) => _then((folder) async {
    if (!await folder.exists()) return;
    await for (final f in folder.list()) {
      if (!names.contains(f.uri.pathSegments.last)) await f.delete();
    }
  });
}
