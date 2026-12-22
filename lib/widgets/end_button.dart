import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';

/// Ends the navigation: a round button at the bottom right of the map (layout
/// by Susi). A tap does not end anything, it asks first. The safe answer
/// ("Nein, weiterfahren") is first and has the focus, so a tap in a hurry does
/// not end the drive. Tapping next to the dialog or going back also keeps
/// navigating.
class EndButton extends StatelessWidget {
  final VoidCallback onEnd;

  /// Diameter; portrait puts it small next to the menu button (Susi).
  final double diameter;

  const EndButton({super.key, required this.onEnd, this.diameter = size});

  static const size = 56.0;
  static const compactSize = 48.0;

  /// Room between the end button and the limit sign above it (landscape); a
  /// board with hours under the sign needs more (Susi: at least 16 dp seen).
  static double signGap({required bool board}) => board ? 20 : 12;

  Future<void> _ask(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text(Texts.endConfirmTitle),
        content: const Text(Texts.endConfirmBody, style: TextStyle(fontSize: 16)),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          FilledButton(
            autofocus: true,
            style: FilledButton.styleFrom(minimumSize: const Size(120, 56)),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text(Texts.endConfirmNo),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                minimumSize: const Size(120, 56),
                backgroundColor: hazardRed,
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(Texts.endConfirmYes),
          ),
        ],
      ),
    );
    if (yes == true) {
      HapticFeedback.mediumImpact();
      onEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: Texts.endButtonSemantics,
      onTap: () => _ask(context),
      excludeSemantics: true,
      child: Material(
        elevation: 4,
        color: stopButton,
        shape: CircleBorder(
            side: context.isDark
                ? const BorderSide(color: darkOutline, width: 2)
                : BorderSide.none),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _ask(context),
          child: SizedBox(
            width: diameter,
            height: diameter,
            child: Icon(Icons.stop_rounded, size: diameter * 0.57, color: Colors.white),
          ),
        ),
      ),
    );
  }
}
