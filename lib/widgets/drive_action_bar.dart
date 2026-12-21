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
    final running = roadworks && _c.reports.openRoadworks != null;
    showLimitPicker(
      context,
      controller: _c,
      anchor: _anchor(),
      roadworks: roadworks,
      roadworksRunning: running,
      landscape: widget.landscape,
      onPick: (sign) => roadworks ? _pickRoadworks(sign) : _c.limits.tapSign(sign),
      onEnd: running ? _endRoadworks : null,
    );
  }

  /// A limit and the mark on the map where the driver is; in running roadworks
  /// a new value changes their limit. The value in force stays on a second
  /// tap: roadworks end only with "Baustelle Ende" (Dimitrios).
  void _pickRoadworks(int sign) {
    final me = _c.me;
    final own = _c.limits.own;
    if (!(own.active && own.sign == sign)) _c.limits.tapSign(sign);
    if (!own.active) return;
    final kmh = own.sign == liftSign ? null : own.sign;
    if (_c.reports.openRoadworks != null) {
      _c.reports.setRoadworksLimit(kmh);
    } else if (me != null) {
      _c.reports.add(ReportKind.roadworks, me, kmh: kmh);
    }
  }

  /// The roadworks end here: their limit ends, the stretch stays on the map.
  void _endRoadworks() {
    final me = _c.me;
    if (me == null) return;
    _c.reports.endRoadworks(me);
    _c.limits.release();
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text(Texts.roadworksEndDone)));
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

  String _semantics(String text, bool active) =>
      active ? '$text ${Texts.actionActiveSuffix}' : text;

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
                  works ? Texts.actionRoadworksRunningSemantics : Texts.actionRoadworksSemantics, warnAmber,
                  ink, ink, works, works ? shown : null, _roadworks),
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
