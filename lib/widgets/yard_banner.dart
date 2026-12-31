import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../texts_guidance.dart';
import 'palette.dart';

/// Instead of the next turn while the car is still in a car park or a yard.
class YardBanner extends StatelessWidget {
  /// In the landscape column: the most height the banner may take.
  final double? maxHeight;

  const YardBanner({super.key, this.maxHeight});

  @override
  Widget build(BuildContext context) {
    final wide = maxHeight != null;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6);
    return Semantics(
      liveRegion: true,
      label: GuidanceTexts.firstToStreet,
      excludeSemantics: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight ?? double.infinity),
        child: Material(
          elevation: 6,
          color: stopButton,
          borderRadius: BorderRadius.circular(wide ? 14 : 16),
          child: Padding(
            padding: EdgeInsets.all(math.min(wide ? 10 : 14, (maxHeight ?? 100) / 4)),
            child: Row(
              children: [
                Icon(Icons.directions_car, color: Colors.white, size: wide ? 40 : 48),
                SizedBox(width: wide ? 10 : 16),
                Expanded(
                  child: Text(
                    GuidanceTexts.firstToStreet,
                    textScaler: scaler,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white, fontSize: wide ? 20 : 22, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
