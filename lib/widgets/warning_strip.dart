import 'package:material_ui/material_ui.dart';

import '../texts.dart';

/// One strip under the manoeuvre banner: icon, title, second line and, with
/// [onClose], a cross.
class WarningStrip extends StatelessWidget {
  final Widget icon;
  final String text;
  final Color fill;
  final Color textColor;
  final String? detail;
  final VoidCallback? onClose;

  const WarningStrip(this.icon, this.text, this.fill, this.textColor, {super.key, this.detail, this.onClose});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(12),
      elevation: 3,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(
            children: [
              icon,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      text,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textColor),
                    ),
                    if (detail != null) Text(detail!, style: TextStyle(fontSize: 14, color: textColor)),
                  ],
                ),
              ),
              if (onClose != null)
                IconButton(
                  icon: Icon(Icons.close, color: textColor),
                  tooltip: Texts.close,
                  onPressed: onClose,
                )
              else
                const SizedBox(width: 10),
            ],
          ),
        ),
      ),
    );
  }
}
