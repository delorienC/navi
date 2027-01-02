import 'dart:ui';

import '../services/sign_reader/sign_view.dart';

/// A place in the picture that may be a sign, in shares of its width and height.
typedef SignMark = ({Rect at, DateTime seen});

/// The frames around the signs of [view], and those of [before] that are not older than
/// [stay]: so they do not flicker.
List<SignMark> marksOf(SignView view, List<SignMark> before, DateTime now, Duration stay) {
  final fresh = [
    for (final (:ring, what: _, sure: _, :chance, wide: _, plate: _, plateSure: _) in view.looks)
      if (chance >= .5)
        (
          at: Rect.fromLTRB(
            (ring.x - ring.radius) / view.width,
            (ring.y - ring.radius) / view.height,
            (ring.x + ring.radius) / view.width,
            (ring.y + ring.radius) / view.height,
          ),
          seen: now,
        ),
  ];
  return [
    ...fresh,
    for (final m in before)
      if (now.difference(m.seen) < stay && !fresh.any((n) => n.at.overlaps(m.at))) m,
  ];
}
