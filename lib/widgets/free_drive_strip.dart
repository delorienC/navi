import 'package:material_ui/material_ui.dart';

import '../texts_free.dart';
import 'app_theme.dart';
import 'palette.dart';

/// The narrow strip "Freie Fahrt / ohne Ziel" in the place of the banner.
class FreeDriveStrip extends StatelessWidget {
  const FreeDriveStrip({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: FreeDriveTexts.semantics,
      excludeSemantics: true,
      child: Material(
        color: context.panelColor,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: context.isDark ? darkRaised : Colors.black12),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.explore, color: routeBlue),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(FreeDriveTexts.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(FreeDriveTexts.detail, style: TextStyle(fontSize: 14, color: context.softTextColor)),
                    ],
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
