import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The blue dot of the position, with an arrow if a direction is known.
class UserMarker extends StatelessWidget {
  final double? heading;
  final bool navigating;
  const UserMarker({super.key, this.heading, this.navigating = false});

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1A73E8);
    if (heading == null) {
      return Container(
        decoration: BoxDecoration(
          color: blue,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
        ),
      );
    }
    return Transform.rotate(
      angle: heading! * math.pi / 180,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
        ),
        padding: const EdgeInsets.all(3),
        child: const FittedBox(child: Icon(Icons.navigation, color: blue)),
      ),
    );
  }
}
