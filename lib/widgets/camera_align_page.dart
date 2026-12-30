import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../logic/camera_watch.dart';
import '../services/sign_reader/camera_frame.dart';
import '../texts_camera.dart';
import 'app_theme.dart';
import 'camera_badges.dart';

/// Shows what the camera sees, grey and only while the car stands: as soon as
/// it rolls the page closes.
class CameraAlignPage extends StatefulWidget {
  const CameraAlignPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const CameraAlignPage()));

  @override
  State<CameraAlignPage> createState() => _CameraAlignPageState();
}

class _CameraAlignPageState extends State<CameraAlignPage> {
  final _watch = CameraWatch.instance;
  ui.Image? _image;
  int _turns = 0;
  bool _drawing = false, _closed = false, _away = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // The phone keeps a small picture of the screen when the app is left: none
    // of the camera shall be in it.
    _lifecycle = AppLifecycleListener(onInactive: () => _leave(true), onResume: () => _leave(false));
    _watch.addListener(_onWatch);
    _watch.preview.addListener(_onFrame);
    // Not while the page is being built: others listen, too.
    scheduleMicrotask(() {
      if (mounted) _watch.align(true);
    });
  }

  @override
  void dispose() {
    _watch.removeListener(_onWatch);
    _watch.preview.removeListener(_onFrame);
    scheduleMicrotask(() => _watch.align(false));
    _lifecycle.dispose();
    _image?.dispose();
    super.dispose();
  }

  void _leave(bool away) => setState(() {
    _away = away;
    if (!away) return;
    _image?.dispose();
    _image = null;
  });

  void _onWatch() {
    if (!mounted || _closed) return;
    if (_watch.standing) return setState(() {});
    _closed = true;
    final route = ModalRoute.of(context);
    if (route != null) Navigator.of(context).removeRoute(route);
  }

  Future<void> _onFrame() async {
    final frame = _watch.preview.value;
    if (frame == null || _drawing || _away) return;
    _drawing = true;
    final image = await greyPicture(frame);
    _drawing = false;
    if (!mounted || _away) return image.dispose();
    setState(() {
      _image?.dispose();
      _image = image;
      _turns = frame.rotation ~/ 90;
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image, trouble = _watch.trouble, seen = _watch.seen;
    return Scaffold(
      appBar: AppBar(title: const Text(CameraTexts.align)),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(CameraTexts.alignHint, style: TextStyle(fontSize: 16)),
              const SizedBox(height: 12),
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (trouble != null || image == null)
                      Text(
                        trouble == null ? CameraTexts.waiting : cameraTroubleText(trouble),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: context.softTextColor),
                      )
                    else
                      Semantics(
                        label: CameraTexts.previewSemantics,
                        image: true,
                        child: RotatedBox(
                          quarterTurns: _turns,
                          child: RawImage(image: image, fit: BoxFit.contain),
                        ),
                      ),
                    if (seen != null) Positioned(bottom: 12, child: SeenCard(seen)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The brightness of [frame] as a small grey picture, not yet turned.
Future<ui.Image> greyPicture(CameraFrame frame, {int width = 640}) {
  final step = (frame.width / width).ceil().clamp(1, frame.width);
  final w = frame.width ~/ step, h = frame.height ~/ step;
  final pixels = Uint8List(w * h * 4);
  var to = 0;
  for (var y = 0; y < h; y++) {
    var from = y * step * frame.yStride;
    for (var x = 0; x < w; x++, from += step) {
      final grey = frame.y[from];
      pixels[to++] = grey;
      pixels[to++] = grey;
      pixels[to++] = grey;
      pixels[to++] = 255;
    }
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(pixels, w, h, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}
