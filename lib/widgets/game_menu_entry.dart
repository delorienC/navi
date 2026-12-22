import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../texts_game.dart';
import 'map_menu.dart';

/// The "Spielemodus" switch of the menu, under the microphone (Susi). Without
/// the microphone it cannot be switched on; while on it shows today's points.
MapMenuEntry gameMenuEntry(NaviController c) {
  final game = c.game;
  final note = !c.mic.on
      ? GameTexts.needsMic
      : (game.on ? GameTexts.scoreLine(game.points) : GameTexts.switchNote);
  return MapMenuEntry(
    icon: Icons.emoji_events,
    tooltip: GameTexts.switchTitle,
    note: note,
    semantics: [
      GameTexts.switchSemantics(game.on),
      if (!c.mic.on) GameTexts.needsMic else if (game.on) GameTexts.scoreSemantics(game.points),
    ].join(' '),
    on: game.on,
    keepOpen: true,
    enabled: c.mic.on || game.on,
    onTap: () => game.setOn(!game.on),
  );
}
