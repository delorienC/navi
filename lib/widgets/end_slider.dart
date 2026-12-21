import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';

/// Ends the navigation only by sliding the handle to the right end. Past 90 %
/// of the way and let go it fires; otherwise the handle springs back, however
/// fast it was thrown. Only a drag that starts on the handle moves it.
class EndSlider extends StatefulWidget {
  final VoidCallback onEnd;
  final bool landscape;

  const EndSlider({super.key, required this.onEnd, this.landscape = false});

  /// Share of the way after which letting go ends the navigation.
  static const threshold = 0.9;

  @override
  State<EndSlider> createState() => _EndSliderState();
}

class _EndSliderState extends State<EndSlider> with SingleTickerProviderStateMixin {
  late final AnimationController _back =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  double _pos = 0; // 0 to 1
  bool _passed = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _back.addListener(() => setState(() => _pos = _from * (1 - Curves.easeOut.transform(_back.value))));
  }

  double _from = 0;

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d, double travel) {
    if (_done) return;
    _back.stop();
    final pos = (_pos + d.delta.dx / travel).clamp(0.0, 1.0);
    if (pos > EndSlider.threshold && !_passed) HapticFeedback.mediumImpact();
    setState(() {
      _pos = pos;
      _passed = pos > EndSlider.threshold;
    });
  }

  void _release() {
    if (_done) return;
    if (_pos > EndSlider.threshold) {
      setState(() {
        _pos = 1;
        _done = true;
      });
      widget.onEnd();
      return;
    }
    _from = _pos;
    _passed = false;
    _back.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final height = widget.landscape ? 48.0 : 56.0;
    final knob = widget.landscape ? 40.0 : 48.0;
    final hit = math.min(56.0, height);
    const gap = 4.0;
    return Semantics(
      button: true,
      label: Texts.endSliderSemantics,
      onTap: _done ? null : widget.onEnd,
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, box) {
          final travel = box.maxWidth - knob - 2 * gap;
          return Stack(children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: context.isDark ? const Color(0xFF5F6368) : stopButton,
                  borderRadius: BorderRadius.circular(height / 2),
                  border: context.isDark ? Border.all(color: darkTextSoft, width: 1.5) : null,
                ),
                child: Center(
                  child: Opacity(
                    opacity: (1 - _pos).clamp(0.0, 1.0),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 40),
                      child: Text(Texts.endSliderLabel,
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: widget.landscape ? 15 : 16,
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: gap - (hit - knob) / 2 + _pos * travel,
              top: (height - hit) / 2,
              child: GestureDetector(
                key: const ValueKey('end-slider-handle'),
                behavior: HitTestBehavior.opaque,
                onHorizontalDragUpdate: (d) => _drag(d, travel),
                onHorizontalDragEnd: (_) => _release(),
                onHorizontalDragCancel: _release,
                child: SizedBox(
                  width: hit,
                  height: hit,
                  child: Center(
                    child: Container(
                      width: knob,
                      height: knob,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                      child: const Icon(Icons.keyboard_double_arrow_right,
                          size: 28, color: stopButton),
                    ),
                  ),
                ),
              ),
            ),
          ]);
        }),
      ),
    );
  }
}
