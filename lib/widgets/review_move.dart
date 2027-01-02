import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/trip_moves.dart';
import '../texts_review.dart';
import 'palette.dart';

/// The buttons beside the map on which a sign is moved.
class ReviewMove extends StatelessWidget {
  final LatLng at;

  /// Which way the car drove.
  final double? bearing;
  final ValueChanged<LatLng> onMoving;
  final VoidCallback onHere, onCancel;

  const ReviewMove({
    super.key,
    required this.at,
    required this.bearing,
    required this.onMoving,
    required this.onHere,
    required this.onCancel,
  });

  Widget _button(String label, VoidCallback onTap, {Color color = neutralGrey}) => Expanded(
    child: FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 56),
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.all(6),
      ),
      onPressed: onTap,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    void shift(double m) => onMoving(pointAhead(at, bearing ?? 0, m));
    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          const Text(ReviewTexts.moveHint, textAlign: TextAlign.center, style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Row(
            children: [
              _button(ReviewTexts.back10, () => shift(-10)),
              const SizedBox(width: 8),
              _button(ReviewTexts.forward10, () => shift(10)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _button(ReviewTexts.here, onHere, color: navGreen),
              const SizedBox(width: 8),
              _button(ReviewTexts.cancel, onCancel),
            ],
          ),
        ],
      ),
    );
  }
}
