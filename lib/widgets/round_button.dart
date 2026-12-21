import 'package:material_ui/material_ui.dart';

/// White round button floating over the map.
class RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  const RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = Colors.black87,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 4,
      shape: const CircleBorder(),
      color: Colors.white,
      child: IconButton(
        icon: Icon(icon, color: color),
        tooltip: tooltip,
        onPressed: onTap,
        iconSize: 26,
        padding: const EdgeInsets.all(12),
      ),
    );
  }
}
