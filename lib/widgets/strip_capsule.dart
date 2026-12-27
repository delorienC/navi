import 'package:material_ui/material_ui.dart';

/// The small pill of a warning on the map in landscape: sign, one line of
/// text and "+n" if more warnings wait.
class StripCapsule extends StatelessWidget {
  final Widget icon;
  final String text;
  final String semantics;
  final Color fill;
  final Color color;
  final int more;
  final VoidCallback? onTap;

  const StripCapsule({
    super.key,
    required this.icon,
    required this.text,
    required this.semantics,
    required this.fill,
    required this.color,
    this.more = 0,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: fill,
        elevation: 4,
        shape: const StadiumBorder(side: BorderSide(color: Colors.white, width: 2)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: SizedBox(
            height: 40,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color),
                    ),
                  ),
                  if (more > 0) ...[
                    const SizedBox(width: 8),
                    Container(
                      width: 20,
                      height: 20,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: color),
                      child: Text(
                        '+$more',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fill),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
