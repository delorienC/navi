import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../logic/limit_groups.dart';
import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../services/road_class.dart';
import '../services/speed_limit.dart';
import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'tempo_sign.dart';

/// How long the picker stays open without a tap.
const limitPickerTimeout = Duration(seconds: 30);

String _groupName(RoadClass c) => switch (c) {
      RoadClass.urban => Texts.speedGroupUrban,
      RoadClass.rural => Texts.speedGroupRural,
      RoadClass.motorway => Texts.speedGroupMotorway,
    };

/// Opens the picker of speed limits over the map, next to [anchor] (the bar of
/// buttons): above it in portrait, over it in landscape. A tap on a value
/// calls [onPick] and closes it; a tap beside it, on the cross or after
/// [limitPickerTimeout] closes it without a change.
Future<void> showLimitPicker(
  BuildContext context, {
  required NaviController controller,
  required Rect anchor,
  required bool roadworks,
  required bool landscape,
  required ValueChanged<int> onPick,
  bool roadworksRunning = false,
  VoidCallback? onEnd,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: Texts.speedPickerCloseSemantics,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (sheet, _, _) => LimitPicker(
      controller: controller,
      anchor: anchor,
      roadworks: roadworks,
      roadworksRunning: roadworksRunning,
      landscape: landscape,
      onEnd: onEnd == null
          ? null
          : () {
              Navigator.of(sheet).pop();
              onEnd();
            },
      onPick: (sign) {
        Navigator.of(sheet).pop();
        onPick(sign);
      },
      onClose: () => Navigator.of(sheet).pop(),
    ),
  );
}

/// The picker itself: three groups (town, country road, motorway) and the
/// lifting sign. The group of the road being driven is stressed.
class LimitPicker extends StatefulWidget {
  final NaviController controller;
  final Rect anchor;
  final bool roadworks;
  final bool landscape;
  final ValueChanged<int> onPick;
  final VoidCallback onClose;

  /// Roadworks go on: the title says so and "Baustelle Ende" is offered.
  final bool roadworksRunning;
  final VoidCallback? onEnd;

  const LimitPicker({
    super.key,
    required this.controller,
    required this.anchor,
    required this.roadworks,
    required this.landscape,
    required this.onPick,
    required this.onClose,
    this.roadworksRunning = false,
    this.onEnd,
  });

  @override
  State<LimitPicker> createState() => _LimitPickerState();
}

class _LimitPickerState extends State<LimitPicker> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(limitPickerTimeout, widget.onClose);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  TempoSignState _stateOf(int sign) {
    final own = widget.controller.limits.own;
    if (own.sign != sign) return TempoSignState.grey;
    return own.blinking ? TempoSignState.blinking : TempoSignState.active;
  }

  String _label(int sign, TempoSignState state) {
    final osm = widget.controller.limits.osm;
    final osmText = osm.kind == SpeedLimitKind.value ? '${osm.kmh}' : Texts.signNoLimit;
    if (sign == liftSign) {
      return switch (state) {
        TempoSignState.grey => Texts.speedLiftSemantics,
        TempoSignState.active => Texts.speedLiftActiveSemantics,
        TempoSignState.blinking => Texts.signLiftBlinking(osmText),
      };
    }
    return switch (state) {
      TempoSignState.grey => Texts.speedValueSemantics(sign),
      TempoSignState.active when widget.roadworksRunning => Texts.speedValueRoadworksActiveSemantics(sign),
      TempoSignState.active => Texts.speedValueActiveSemantics(sign),
      TempoSignState.blinking => Texts.signBlinking(sign, osmText),
    };
  }

  Widget _sign(int sign, double d) {
    final state = _stateOf(sign);
    return SizedBox(
      width: d,
      height: math.max(48, d),
      child: TempoSign(
        key: ValueKey('pick-sign-$sign'),
        sign: sign,
        diameter: d,
        state: state,
        semanticsLabel: _label(sign, state),
        onTap: () {
          _timer?.cancel();
          widget.onPick(sign);
        },
      ),
    );
  }

  Widget _group(RoadClass road, List<int> values, double d, bool current) {
    final name = _groupName(road);
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: Texts.speedGroupSemantics(name),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(name,
              style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 12,
                  fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                  color: current ? context.textColor : context.softTextColor)),
          const SizedBox(height: 4),
          Wrap(spacing: 4, runSpacing: 4, children: [for (final v in values) _sign(v, d)]),
        ]),
      ),
    );
  }

  /// "Baustelle Ende" (Susi): full width, 56 dp, amber, a flag.
  Widget _end() {
    return Semantics(
      button: true,
      label: Texts.roadworksEndSemantics,
      excludeSemantics: true,
      onTap: widget.onEnd,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: warnAmber,
          shape: const StadiumBorder(),
          child: InkWell(
            key: const ValueKey('roadworks-end'),
            customBorder: const StadiumBorder(),
            onTap: () {
              _timer?.cancel();
              widget.onEnd?.call();
            },
            child: const SizedBox(
              height: 56,
              width: double.infinity,
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.flag, color: ink),
                SizedBox(width: 8),
                Text(Texts.roadworksEnd,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final a = widget.anchor;
    final width = widget.landscape ? 296.0 : math.min(size.width - 24, 420.0);
    final left = widget.landscape ? math.max(12.0, a.left) : 12.0 + pad.left;
    final bottom = widget.landscape
        ? math.max(8.0, size.height - a.bottom)
        : math.max(8.0, size.height - a.top + 8);
    final inner = width - 24;
    final d = widget.landscape ? 48.0 : ((inner - 16) / 5).floorToDouble().clamp(48.0, 56.0);
    final road = widget.controller.limits.roadClass;
    return Stack(children: [
      Positioned(
        left: left,
        bottom: bottom,
        width: width,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: math.max(160.0, size.height - bottom - pad.top - 8)),
          child: Material(
            elevation: 8,
            color: context.panelColor,
            borderRadius: BorderRadius.circular(20),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                                widget.roadworksRunning
                                    ? Texts.speedPickerTitleRoadworksRunning
                                    : widget.roadworks
                                        ? Texts.speedPickerTitleRoadworks
                                        : Texts.speedPickerTitle,
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w600, color: context.textColor)),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('pick-close'),
                          tooltip: Texts.speedPickerClose,
                          constraints: const BoxConstraints.tightFor(width: 48, height: 48),
                          icon: const Icon(Icons.close),
                          onPressed: widget.onClose,
                        ),
                      ]),
                      if (widget.onEnd != null) _end(),
                      for (final g in limitGroups)
                        _group(
                            g.roadClass,
                            // The lifting sign sits round in the last row, so
                            // nothing is cut off in landscape (Susi).
                            [...g.values, if (g == limitGroups.last) liftSign],
                            d,
                            g.roadClass == road),
                    ]),
              ),
            ),
          ),
        ),
      ),
    ]);
  }
}
