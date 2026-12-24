import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';

const _altGrey = Color(0xFF9AA0A6);

/// The routes not chosen, in grey; a tap on one chooses it.
class OtherRoutesLayer extends StatefulWidget {
  final List<RouteResult> routes;
  final int selected;
  final void Function(int index) onChoose;
  const OtherRoutesLayer({super.key, required this.routes, required this.selected, required this.onChoose});

  @override
  State<OtherRoutesLayer> createState() => _OtherRoutesLayerState();
}

class _OtherRoutesLayerState extends State<OtherRoutesLayer> {
  final LayerHitNotifier<int> _hit = ValueNotifier(null);

  @override
  void dispose() {
    _hit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.deferToChild,
        onTap: () {
          final at = _hit.value?.hitValues.firstOrNull;
          if (at != null) widget.onChoose(at);
        },
        child: PolylineLayer<int>(
          hitNotifier: _hit,
          minimumHitbox: 24,
          polylines: [
            for (final (i, r) in widget.routes.indexed)
              if (i != widget.selected)
                Polyline(
                  points: r.points,
                  strokeWidth: 6,
                  color: _altGrey,
                  borderStrokeWidth: 2,
                  borderColor: Colors.white,
                  hitValue: i,
                ),
          ],
        ),
      );
}
