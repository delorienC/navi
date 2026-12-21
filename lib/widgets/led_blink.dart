import 'package:material_ui/material_ui.dart';

import 'led_digits.dart';

/// Gives [builder] an alpha that blinks once per second (on 0.6 s, off 0.4 s,
/// never fully off). With reduced motion or when not [active] it stays 1.
class LedBlink extends StatefulWidget {
  final bool active;
  final Widget Function(BuildContext context, double alpha) builder;

  const LedBlink({super.key, required this.active, required this.builder});

  @override
  State<LedBlink> createState() => _LedBlinkState();
}

class _LedBlinkState extends State<LedBlink> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 1));
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(LedBlink old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.active && !_still) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || _still) return widget.builder(context, 1);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => widget.builder(context, LedMath.blinkAlpha(_c.value)),
    );
  }
}
