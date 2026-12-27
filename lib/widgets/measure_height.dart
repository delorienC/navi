import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// Reports the height of its child after each layout.
class MeasureHeight extends StatefulWidget {
  final ValueChanged<double> onHeight;
  final Widget child;

  const MeasureHeight({super.key, required this.onHeight, required this.child});

  @override
  State<MeasureHeight> createState() => _MeasureHeightState();
}

class _MeasureHeightState extends State<MeasureHeight> {
  double? _last;

  @override
  Widget build(BuildContext context) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final h = context.size?.height;
      if (h != null && h != _last) {
        _last = h;
        widget.onHeight(h);
      }
    });
    return widget.child;
  }
}
