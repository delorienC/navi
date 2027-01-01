import 'dart:math' as math;

import 'drive_hints.dart' show Axes;

/// Plain sums with directions in the phone's frame.
extension AxesMath on Axes {
  Axes operator +(Axes o) => (x: x + o.x, y: y + o.y, z: z + o.z);
  Axes operator -(Axes o) => (x: x - o.x, y: y - o.y, z: z - o.z);
  Axes operator *(double by) => (x: x * by, y: y * by, z: z * by);
  double dot(Axes o) => x * o.x + y * o.y + z * o.z;
  Axes cross(Axes o) => (x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x);
  double get size => math.sqrt(dot(this));

  /// The same direction with the length 1.
  Axes get unit => this * (1 / size);

  /// Degrees between the two.
  double apart(Axes o) => math.acos((dot(o) / (size * o.size)).clamp(-1.0, 1.0)) * 180 / math.pi;
}
