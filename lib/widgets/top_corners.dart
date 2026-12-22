import 'package:material_ui/material_ui.dart';

import 'map_menu.dart';

/// The row under the banner in portrait: [leading] at the top left, the menu
/// at the top right and the microphone left of it, its messages in a line of
/// their own below. The open menu lies over all of them.
class TopCorners extends StatelessWidget {
  final Widget leading;

  /// Width [leading] takes, so the microphone never reaches it.
  final double leadingWidth;
  final Widget mic;
  final Widget menu;

  /// The messages of the microphone.
  final Widget pills;

  /// Room at the right the messages keep free, for the column of signs.
  static const columnRoom = 72.0 + 8;

  const TopCorners({
    super.key,
    required this.leading,
    required this.leadingWidth,
    required this.mic,
    required this.menu,
    required this.pills,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 2, right: 2),
      child: Stack(children: [
        Align(alignment: Alignment.topLeft, child: leading),
        Padding(
          padding: EdgeInsets.only(left: leadingWidth + 8, right: MapMenu.size),
          child: Align(alignment: Alignment.topRight, child: mic),
        ),
        Padding(
          // The pill brings 8 dp of its own.
          padding: const EdgeInsets.only(top: MapMenu.size - 8, right: columnRoom),
          child: Align(alignment: Alignment.topRight, child: pills),
        ),
        Align(alignment: Alignment.topRight, child: menu),
      ]),
    );
  }
}
