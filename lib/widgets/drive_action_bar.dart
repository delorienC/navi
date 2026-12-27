import 'package:material_ui/material_ui.dart';

import '../logic/limit_actions.dart';
import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../logic/road_report.dart';
import '../texts.dart';
import '../texts_mic.dart';
import 'action_button.dart';
import 'limit_picker.dart';
import 'palette.dart';

/// Height of one button in portrait by screen height: 56 dp under 700,
/// 60 dp up to 840, 64 dp above. The four buttons stand in one row, each
/// 80 dp wide on 360 dp (8 dp margin and gaps).
double actionButtonHeight(double screenHeight) => screenHeight < 700 ? 56 : (screenHeight <= 840 ? 60 : 64);

/// Height of the whole bar: one row of buttons in portrait and landscape
/// (side by side in portrait too, so the map gets the room).
double actionBarHeight(bool landscape, double screenHeight) => landscape ? 64 : actionButtonHeight(screenHeight);

/// The four buttons at the bottom left: speed limit, roadworks (a limit and a
/// mark on the map), closure and jam (a mark on the route and a new route that
/// avoids it). A button that is on switches off with a second tap.
class DriveActionBar extends StatefulWidget {
  final NaviController controller;
  final bool landscape;

  /// Microphone mode: the buttons only show what to say and cannot be tapped.
  final bool voiceMode;

  const DriveActionBar({super.key, required this.controller, required this.landscape, this.voiceMode = false});

  @override
  State<DriveActionBar> createState() => _DriveActionBarState();
}

class _DriveActionBarState extends State<DriveActionBar> {
  late final _actions = LimitActions(widget.controller);

  NaviController get _c => widget.controller;

  void _openPicker({required bool roadworks}) {
    final running = roadworks && _c.reports.openRoadworks != null;
    showLimitPicker(
      context,
      controller: _c,
      roadworks: roadworks,
      roadworksRunning: running,
      onPick: (sign) => widget.controller.tripInputs.tappedIn(
        () => roadworks ? _actions.setRoadworks(sign) : _actions.setLimit(sign),
      ),
      onEnd: running ? _endRoadworks : null,
    );
  }

  void _endRoadworks() {
    if (!_actions.endRoadworks()) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text(Texts.roadworksEndDone)));
  }

  void _roadworks() => _openPicker(roadworks: true);

  void _block(ReportKind kind) {
    final made = _c.reports.ofKind(kind);
    if (made != null) {
      _c.reporter.undo(made.id);
    } else {
      _c.reporter.reportBlock(kind);
    }
  }

  String _semantics(String text, bool active) => active ? '$text ${Texts.actionActiveSuffix}' : text;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final own = _c.limits.own;
        final works = _c.reports.openRoadworks != null;
        final closure = _c.reports.has(ReportKind.closure);
        final jam = _c.reports.has(ReportKind.jam);
        final shown = own.sign != null && own.sign != liftSign ? '${own.sign}' : null;
        final buttons = [
          _button(
            const ValueKey('action-speed'),
            Icons.speed,
            Texts.actionSpeedLimit,
            _semantics(Texts.actionSpeedLimitSemantics, own.active && !works),
            Colors.white,
            hazardRed,
            ink,
            own.active && !works,
            shown == null || works ? null : shown,
            () => _openPicker(roadworks: false),
            MicTexts.hintLimitShort,
          ),
          _button(
            const ValueKey('action-roadworks'),
            Icons.construction,
            Texts.actionRoadworks,
            works ? Texts.actionRoadworksRunningSemantics : Texts.actionRoadworksSemantics,
            warnAmber,
            ink,
            ink,
            works,
            works ? shown : null,
            _roadworks,
            MicTexts.hintRoadworks,
          ),
          _button(
            const ValueKey('action-closure'),
            Icons.block,
            Texts.actionClosure,
            _semantics(Texts.actionClosureSemantics, closure),
            hazardRed,
            Colors.white,
            Colors.white,
            closure,
            null,
            () => _block(ReportKind.closure),
            MicTexts.hintClosure,
          ),
          _button(
            const ValueKey('action-jam'),
            Icons.traffic,
            Texts.actionJam,
            _semantics(Texts.actionJamSemantics, jam),
            hazardRedDark,
            Colors.white,
            Colors.white,
            jam,
            null,
            () => _block(ReportKind.jam),
            MicTexts.hintJam,
          ),
        ];
        return Semantics(
          container: true,
          label: Texts.actionBarSemantics,
          child: SizedBox(
            height: actionBarHeight(widget.landscape, MediaQuery.sizeOf(context).height),
            child: Row(children: _spaced(buttons)),
          ),
        );
      },
    );
  }

  /// The buttons side by side, each as wide as the others, 8 dp apart.
  List<Widget> _spaced(List<Widget> buttons) => [
    for (var i = 0; i < buttons.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: buttons[i])],
  ];

  Widget _button(
    Key key,
    IconData icon,
    String label,
    String semantics,
    Color fill,
    Color iconColor,
    Color textColor,
    bool active,
    String? badge,
    VoidCallback onTap, [
    String? hint,
  ]) {
    return ActionButton(
      key: key,
      icon: icon,
      label: label,
      semanticsLabel: widget.voiceMode && hint != null ? MicTexts.buttonSemantics(label, hint) : semantics,
      hint: widget.voiceMode ? hint : null,
      compact: !widget.landscape,
      fill: fill,
      foreground: textColor,
      iconColor: iconColor,
      active: active,
      badge: badge,
      onTap: onTap,
    );
  }
}
