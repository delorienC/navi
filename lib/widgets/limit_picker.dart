import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../logic/own_limit.dart';
import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'tempo_sign.dart';

/// How long the picker stays open without a tap: the driver looks at
/// the phone as briefly as possible.
const limitPickerTimeout = Duration(seconds: 8);

/// The smallest a cell of the grid and a button may be, in dp (about 12 mm).
const double pickerMinCell = 76;
const double _gap = 8;

/// Opens the picker over the whole screen. A tap on a value calls [onPick] and
/// closes it at once (no closing animation, so a tap straight after it reaches
/// the buttons below); "Abbrechen", the cross or [limitPickerTimeout] close it
/// without a change.
Future<void> showLimitPicker(
  BuildContext context, {
  required NaviController controller,
  required bool roadworks,
  required ValueChanged<int> onPick,
  bool roadworksRunning = false,
  VoidCallback? onEnd,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: Texts.pickerCancelSemantics,
    barrierColor: Colors.transparent,
    transitionDuration: Duration.zero,
    pageBuilder: (sheet, _, _) => LimitPicker(
      controller: controller,
      roadworks: roadworks,
      roadworksRunning: roadworksRunning,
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

/// The picker: one flat grid of all values, the most picked first, and the
/// lifting sign among them.
class LimitPicker extends StatefulWidget {
  final NaviController controller;
  final bool roadworks;
  final ValueChanged<int> onPick;
  final VoidCallback onClose;

  /// Roadworks go on: "Baustelle Ende" is offered on top.
  final bool roadworksRunning;
  final VoidCallback? onEnd;

  const LimitPicker({
    super.key,
    required this.controller,
    required this.roadworks,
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
    _timer = Timer(limitPickerTimeout, _timeout);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Closes only if this picker is still the top route: a late timer must not
  /// close something else.
  void _close() {
    _timer?.cancel();
    if (!mounted) return;
    if (ModalRoute.of(context)?.isCurrent ?? true) widget.onClose();
  }

  void _timeout() {
    if (!mounted) return;
    _close();
    SemanticsService.sendAnnouncement(View.of(context), Texts.pickerClosedAnnouncement, TextDirection.ltr);
  }

  void _pick(int sign) {
    _timer?.cancel();
    widget.onPick(sign);
  }

  TempoSignState _stateOf(int sign) {
    final own = widget.controller.limits.own;
    if (own.sign != sign) return TempoSignState.grey;
    return TempoSignState.active;
  }

  String _label(int sign, TempoSignState state) {
    if (sign == liftSign) {
      return switch (state) {
        TempoSignState.grey => Texts.speedLiftSemantics,
        TempoSignState.active => Texts.speedLiftActiveSemantics,
      };
    }
    return switch (state) {
      TempoSignState.grey => Texts.pickerValueSemantics(sign, roadworks: widget.roadworks),
      TempoSignState.active when widget.roadworksRunning => Texts.speedValueRoadworksActiveSemantics(sign),
      TempoSignState.active => Texts.speedValueActiveSemantics(sign),
    };
  }

  Widget _cell(int sign, double w, double h) {
    final state = _stateOf(sign);
    final d = math.max(64.0, math.min(w, h) - _gap);
    return SizedBox(
      width: w,
      height: h,
      child: TempoSign(
        key: ValueKey('pick-sign-$sign'),
        sign: sign,
        diameter: d,
        state: state,
        semanticsLabel: _label(sign, state),
        onTap: () => _pick(sign),
      ),
    );
  }

  /// The grid fills the free area; below [pickerMinCell] per row it scrolls.
  Widget _grid(List<int> values) {
    return LayoutBuilder(
      builder: (context, box) {
        final cols = math.max(3, (box.maxWidth / 96).floor());
        final rows = (values.length / cols).ceil();
        final w = (box.maxWidth - (cols - 1) * _gap) / cols;
        final fit = (box.maxHeight - (rows - 1) * _gap) / rows;
        final h = math.max(pickerMinCell, fit);
        return SingleChildScrollView(
          child: Column(
            children: [
              for (var r = 0; r < rows; r++) ...[
                if (r > 0) const SizedBox(height: _gap),
                Row(
                  children: [
                    for (var c = 0; c < cols; c++) ...[
                      if (c > 0) const SizedBox(width: _gap),
                      if (r * cols + c < values.length)
                        _cell(values[r * cols + c], w, h)
                      else
                        SizedBox(width: w, height: h),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  /// "Baustelle Ende": full width, 64 dp, amber, a flag.
  Widget _end() {
    return Padding(
      padding: const EdgeInsets.only(bottom: _gap),
      child: Semantics(
        button: true,
        label: Texts.roadworksEndSemantics,
        excludeSemantics: true,
        onTap: widget.onEnd,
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
              height: 64,
              width: double.infinity,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.flag, color: ink, size: 32),
                  SizedBox(width: 8),
                  Text(
                    Texts.roadworksEnd,
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    final title = widget.roadworks ? Texts.pickerTitleRoadworks : Texts.pickerTitleLimit;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            label: Texts.pickerSemantics(title),
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: context.textColor),
                ),
                Text(Texts.pickerSubtitle, style: TextStyle(fontSize: 16, color: context.softTextColor)),
              ],
            ),
          ),
        ),
        IconButton(
          key: const ValueKey('pick-close'),
          tooltip: Texts.pickerCancelSemantics,
          constraints: const BoxConstraints.tightFor(width: 56, height: 56),
          icon: const Icon(Icons.close, size: 32),
          onPressed: _close,
        ),
      ],
    );
  }

  Widget _cancel() {
    return Padding(
      padding: const EdgeInsets.only(top: _gap),
      child: Semantics(
        button: true,
        label: Texts.pickerCancelSemantics,
        excludeSemantics: true,
        onTap: _close,
        child: SizedBox(
          width: double.infinity,
          height: 56,
          child: OutlinedButton(
            key: const ValueKey('pick-cancel'),
            onPressed: _close,
            child: const Text(Texts.pickerCancel, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.panelColor,
      child: SafeArea(
        minimum: const EdgeInsets.all(12),
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(),
              const SizedBox(height: 8),
              if (widget.onEnd != null) _end(),
              Expanded(child: _grid(widget.controller.limitRanking.order)),
              _cancel(),
            ],
          ),
        ),
      ),
    );
  }
}
