import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../logic/trip_inputs.dart';
import '../texts_camera.dart';
import 'review_photo_page.dart';

/// Where a question is about: the small picture of the sign and the whole photo, if there
/// are any, and the [map] beside them. Without a picture the map has all the room.
class ReviewPlace extends StatefulWidget {
  final TripInputs inputs;

  /// The entry whose pictures are shown, null for none.
  final TripEntry? entry;

  /// What the sign is called, below the large photo.
  final String name;
  final Widget map;

  const ReviewPlace({super.key, required this.inputs, required this.entry, required this.name, required this.map});

  static const size = Size(120, 180), _cut = Size(120, 100), _photo = Size(120, 72);

  @override
  State<ReviewPlace> createState() => _ReviewPlaceState();
}

class _ReviewPlaceState extends State<ReviewPlace> {
  Uint8List? _cut, _photo;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(ReviewPlace old) {
    super.didUpdateWidget(old);
    if (old.entry?.picture != widget.entry?.picture || old.entry?.photo != widget.entry?.photo) _read();
  }

  Future<void> _read() async {
    final entry = widget.entry, read = widget.inputs.pictures.read;
    _cut = _photo = null;
    if (entry == null || !entry.hasPicture) return;
    final cut = entry.picture == null ? null : await read(entry.picture!);
    final photo = entry.photo == null ? null : await read(entry.photo!);
    if (!mounted || entry.picture != widget.entry?.picture || entry.photo != widget.entry?.photo) return;
    setState(() {
      _cut = cut;
      _photo = photo;
    });
  }

  Widget _picture(Uint8List bytes, Size size) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Image.memory(
      bytes,
      width: size.width,
      height: size.height,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );

  Widget _pictures(Uint8List? cut, Uint8List? photo) {
    if (photo == null) {
      return Semantics(
        container: true,
        label: CameraTexts.pictureSemantics,
        image: true,
        child: _picture(cut!, ReviewPlace.size),
      );
    }
    void open() => ReviewPhotoPage.open(context, photo, widget.name, widget.entry?.box);
    // A node of its own: else a screen reader takes the whole entry for the picture.
    return Semantics(
      container: true,
      label: CameraTexts.pictureOpens,
      image: true,
      button: true,
      onTap: open,
      child: GestureDetector(
        key: const ValueKey('open-photo'),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: open,
        child: Column(
          children: [
            if (cut != null) ...[_picture(cut, ReviewPlace._cut), const SizedBox(height: 8)],
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                _picture(photo, ReviewPlace._photo),
                const Padding(
                  padding: EdgeInsets.all(4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    child: Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.zoom_in, size: 20, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cut = _cut, photo = _photo;
    final map = ClipRRect(borderRadius: BorderRadius.circular(12), child: widget.map);
    // The map keeps its place in the tree: it does not load again when the picture is there.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cut != null || photo != null)
          Padding(padding: const EdgeInsets.only(right: 8), child: _pictures(cut, photo)),
        Expanded(
          key: const ValueKey('map'),
          child: SizedBox(height: double.infinity, child: map),
        ),
      ],
    );
  }
}
