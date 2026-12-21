import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../logic/road_report.dart';
import '../texts.dart';
import 'action_button.dart';
import 'limit_picker.dart';
import 'palette.dart';

/// Height of the row of buttons, portrait and landscape (Susi).
const double actionBarHeight = 64;

/// The four buttons at the bottom left: speed limit, roadworks (a limit and a
/// mark on the map), closure and jam (a mark on the route and a new route that
/// avoids it). A button that is on switches off with a second tap.
class DriveActionBar extends StatefulWidget {
  final NaviController controller;
  final bool landscape;

  const DriveActionBar({super.key, required this.controller, required this.landscape});

  @override
  State<DriveActionBar> createState() => _DriveActionBarState();
}

class _DriveActionBarState extends State<DriveActionBar> {
  final _key = GlobalKey();

  NaviController get _c => widget.controller;

  Rect _anchor() {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return Rect.zero;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  void _openPicker({required bool roadworks}) {
    showLimitPicker(
      context,
      controller: _c,
      anchor: _anchor(),
      roadworks: roadworks,
      landscape: widget.landscape,
      onPick: (sign) => roadworks ? _pickRoadworks(sign) : _c.limits.tapSign(sign),
    );
  }

  /// A limit and the mark on the map where the driver is. If the tap switched
  /// the limit off, the mark goes with it (the controller sees to that).
  void _pickRoadworks(int sign) {
    final me = _c.me;
    if (me == null) return;
    _c.limits.tapSign(sign);
    final own = _c.limits.own;
    if (!own.active) return;
    _c.reports.add(ReportKind.roadworks, me, kmh: own.sign == liftSign ? null : own.sign);
  }

  void _roadworks() {
    if (!_c.reports.has(ReportKind.roadworks)) return _openPicker(roadworks: true);
    _c.reports.removeKind(ReportKind.roadworks);
    _c.limits.release();
  }

  void _block(ReportKind kind) {
    final made = _c.reports.ofKind(kind);
    if (made != null) {
      _c.reporter.undo(made.id);
    } else {
      _c.reporter.reportBlock(kind);
    }
  }

  String _semantics(String text, bool active) =>
      active ? '$text ${Texts.actionActiveSuffix}' : text;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final own = _c.limits.own;
        final works = _c.reports.has(ReportKind.roadworks);
        final closure = _c.reports.has(ReportKind.closure);
        final jam = _c.reports.has(ReportKind.jam);
        final shown = own.sign != null && own.sign != liftSign ? '${own.sign}' : null;
        return Semantics(
          container: true,
          label: Texts.actionBarSemantics,
          child: SizedBox(
            key: _key,
            height: actionBarHeight,
            child: Row(children: [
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
              ),
              _gap(),
              _button(const ValueKey('action-roadworks'), Icons.construction, Texts.actionRoadworks,
                  _semantics(Texts.actionRoadworksSemantics, works), warnAmber, ink, ink, works, null, _roadworks),
              _gap(),
              _button(const ValueKey('action-closure'), Icons.block, Texts.actionClosure,
                  _semantics(Texts.actionClosureSemantics, closure), hazardRed, Colors.white, Colors.white, closure,
                  null, () => _block(ReportKind.closure)),
              _gap(),
              _button(const ValueKey('action-jam'), Icons.traffic, Texts.actionJam,
                  _semantics(Texts.actionJamSemantics, jam), hazardRedDark, Colors.white, Colors.white, jam, null,
                  () => _block(ReportKind.jam)),
            ]),
          ),
        );
      },
    );
  }

  Widget _gap() => const SizedBox(width: 8);

  Widget _button(Key key, IconData icon, String label, String semantics, Color fill, Color iconColor,
      Color textColor, bool active, String? badge, VoidCallback onTap) {
    return Expanded(
      child: ActionButton(
        key: key,
        icon: icon,
        label: label,
        semanticsLabel: semantics,
        fill: fill,
        foreground: textColor,
        iconColor: iconColor,
        active: active,
        badge: badge,
        onTap: onTap,
      ),
    );
  }
}
