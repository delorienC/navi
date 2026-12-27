import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// White round button floating over the map.
class RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// Null: the normal icon colour of the theme.
  final Color? color;

  /// Outer size in dp; null keeps the usual 50 dp. In the car 56 is better.
  final double? diameter;

  const RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color,
    this.diameter,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      shape: const CircleBorder(),
      color: context.isDark ? darkRaised : Colors.white,
      child: IconButton(
        icon: Icon(icon, color: color ?? (context.isDark ? darkText : Colors.black87)),
        tooltip: tooltip,
        onPressed: onTap,
        iconSize: 26,
        padding: const EdgeInsets.all(12),
        constraints: diameter == null ? null : BoxConstraints.tightFor(width: diameter, height: diameter),
      ),
    );
  }
}
