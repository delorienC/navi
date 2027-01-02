import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../services/sign_reader/sign_view.dart' show SignBox;
import '../texts.dart';
import '../texts_camera.dart';

/// The whole photo of a sign on black, to zoom in, with a frame around the sign.
class ReviewPhotoPage extends StatelessWidget {
  final Uint8List photo;

  /// What the sign is called.
  final String name;
  final SignBox? box;

  const ReviewPhotoPage({super.key, required this.photo, required this.name, this.box});

  static Future<void> open(BuildContext context, Uint8List photo, String name, SignBox? box) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => ReviewPhotoPage(photo: photo, name: name, box: box),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final box = this.box;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          // Else the photo is only as wide as the button over it.
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: InteractiveViewer(
                      maxScale: 8,
                      child: Center(
                        child: CustomPaint(
                          key: const ValueKey('sign-frame'),
                          foregroundPainter: box == null ? null : _Frame(box),
                          child: Image.memory(
                            photo,
                            fit: BoxFit.contain,
                            semanticLabel: CameraTexts.photoSemantics,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Over the photo: lying, the phone has no height to spare.
                  IconButton(
                    style: IconButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.black54,
                      minimumSize: const Size.square(56),
                    ),
                    icon: const Icon(Icons.close, size: 30),
                    tooltip: Texts.close,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  const Text(
                    CameraTexts.photoNote,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Frame extends CustomPainter {
  final SignBox box;
  const _Frame(this.box);

  @override
  void paint(Canvas canvas, Size size) {
    final half = box.r * size.width * 1.3 + 3;
    final around = Rect.fromCircle(center: Offset(box.x * size.width, box.y * size.height), radius: half);
    final line = Paint()..style = PaintingStyle.stroke;
    canvas
      ..drawRect(
        around,
        line
          ..color = Colors.black
          ..strokeWidth = 4,
      )
      ..drawRect(
        around,
        line
          ..color = Colors.white
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(_Frame old) => old.box != box;
}
