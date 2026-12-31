import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../logic/trip_inputs.dart';
import '../texts_camera.dart';

/// Where a question is about: the small picture of the sign, if there is one, and the
/// [map] beside it. Without a picture the map has all the room.
class ReviewPlace extends StatefulWidget {
  final TripInputs inputs;

  /// The name of the picture, null for none.
  final String? picture;
  final Widget map;

  const ReviewPlace({super.key, required this.inputs, required this.picture, required this.map});

  static const size = Size(120, 180);

  @override
  State<ReviewPlace> createState() => _ReviewPlaceState();
}

class _ReviewPlaceState extends State<ReviewPlace> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(ReviewPlace old) {
    super.didUpdateWidget(old);
    if (old.picture != widget.picture) _read();
  }

  Future<void> _read() async {
    final name = widget.picture;
    _bytes = null;
    if (name == null) return;
    final bytes = await widget.inputs.pictures.read(name);
    if (mounted && name == widget.picture) setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes, corners = BorderRadius.circular(12);
    final map = ClipRRect(borderRadius: corners, child: widget.map);
    // The map keeps its place in the tree: it does not load again when the picture is there.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bytes != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ClipRRect(
              borderRadius: corners,
              child: Image.memory(
                bytes,
                width: ReviewPlace.size.width,
                height: ReviewPlace.size.height,
                fit: BoxFit.contain,
                semanticLabel: CameraTexts.pictureSemantics,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ),
        Expanded(
          key: const ValueKey('map'),
          child: SizedBox(height: double.infinity, child: map),
        ),
      ],
    );
  }
}
