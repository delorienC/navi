import 'dart:typed_data';

/// One picture of the camera as YUV 4:2:0 planes. It is only held in memory.
class CameraFrame {
  final Uint8List y, u, v;
  final int width, height;

  /// Bytes from one row to the next in the y plane and in the u and v planes.
  final int yStride, uvStride;

  /// Bytes from one u (or v) value to the next in a row.
  final int uvPixelStride;

  /// Degrees to turn the picture clockwise until it is upright: 0, 90, 180 or 270.
  final int rotation;

  const CameraFrame({
    required this.y,
    required this.u,
    required this.v,
    required this.width,
    required this.height,
    required this.yStride,
    required this.uvStride,
    required this.uvPixelStride,
    required this.rotation,
  });
}
