import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'speed_widgets.dart';

/// One of the four buttons at the bottom left: a rounded square with a symbol
/// and its name below (never the symbol alone). [badge] is a small number on
/// the corner, [active] a white ring.
class ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String semanticsLabel;
  final Color fill;
  final Color foreground;

  /// Colour of the symbol; the name's colour when null.
  final Color? iconColor;
  final bool active;
  final String? badge;
  final VoidCallback onTap;

  /// Microphone mode: a second line says what to say, the button is not a
  /// button any more (no tap, no button semantics).
  final String? hint;

  /// Portrait row of four narrow buttons: name 12 sp, hint 11 sp.
  final bool compact;

  const ActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.semanticsLabel,
    required this.fill,
    required this.foreground,
    required this.onTap,
    this.iconColor,
    this.active = false,
    this.badge,
    this.hint,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final dark = context.isDark;
    final spoken = hint != null;
    final body = Semantics(
      button: !spoken,
      selected: active,
      label: semanticsLabel,
      excludeSemantics: true,
      onTap: spoken ? null : onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Material(
              elevation: 2,
              color: fill,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: active
                    ? BorderSide(color: dark ? Colors.white : foreground, width: 3)
                    : dark
                    ? const BorderSide(color: darkOutline, width: 1.5)
                    : BorderSide.none,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
                child: Padding(
                  // the ring is 3 dp wide, the texts stay clear of it
                  padding: EdgeInsets.symmetric(horizontal: active ? 5 : 2, vertical: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (!spoken) Icon(icon, size: 24, color: iconColor ?? foreground),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: compact ? 12 : 14,
                              fontWeight: FontWeight.w700,
                              color: foreground,
                            ),
                          ),
                        ),
                      ),
                      if (hint != null)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              hint!,
                              style: TextStyle(fontSize: compact ? 11 : 12, color: foreground),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (badge != null)
            Positioned(
              right: -4,
              top: -6,
              child: Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFD93025), width: 28 * limitRingWidth),
                ),
                child: switch (int.tryParse(badge!)) {
                  final kmh? => LimitNumber(kmh: kmh, size: 28),
                  null => Text(
                    badge!,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF202124)),
                  ),
                },
              ),
            ),
        ],
      ),
    );
    return spoken ? IgnorePointer(child: body) : body;
  }
}
