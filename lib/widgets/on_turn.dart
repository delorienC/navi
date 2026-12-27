import 'package:flutter/widgets.dart';

/// Tells when the phone was turned between upright and sideways, after the
/// new layout stands.
class OnTurn extends StatefulWidget {
  final VoidCallback onTurned;
  final Widget child;
  const OnTurn({super.key, required this.onTurned, required this.child});

  @override
  State<OnTurn> createState() => _OnTurnState();
}

class _OnTurnState extends State<OnTurn> {
  bool? _wide;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context), wide = size.width > size.height;
    if (_wide != null && wide != _wide) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onTurned();
      });
    }
    _wide = wide;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
