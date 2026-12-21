import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../services/format.dart';
import '../texts.dart';
import '../traffic_models.dart';
import 'palette.dart';
import 'traffic_symbols.dart';

/// Most strips shown at the same time.
const _maxStrips = 2;

/// Strips under the manoeuvre banner: closure, no GPS, jam, no connection and
/// roadworks, in this order. The banner itself stays, its instruction may be old.
class StatusStrips extends StatelessWidget {
  final NaviController controller;
  final void Function(RouteTrafficEvent report) onOpen;

  const StatusStrips({super.key, required this.controller, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final along = c.along;
    final ahead = c.nav?.arrived ?? false ? <RouteTrafficEvent>[] : c.traffic.ahead(along);
    RouteTrafficEvent? first(TrafficKind kind, double within) {
      for (final r in ahead) {
        if (r.event.kind == kind && r.alongStart - along <= within) return r;
      }
      return null;
    }

    final closure = first(TrafficKind.closure, 30000);
    final jam = first(TrafficKind.jam, 20000);
    final works = first(TrafficKind.roadworks, 10000);
    final strips = <Widget>[
      if (closure != null)
        _trafficStrip(closure, along, Texts.closureOnRoute, hazardRedDark, Colors.white),
      if (c.gpsLost && !(c.nav?.arrived ?? false))
        _strip(const Icon(Icons.gps_off, color: Colors.white, size: 22), Texts.noGps,
            neutralGrey, Colors.white),
      if (jam != null) _trafficStrip(jam, along, Texts.jam, hazardRed, Colors.white),
      if (c.rerouteFailed)
        _strip(const Icon(Icons.cloud_off, color: ink, size: 22), Texts.offlineBanner,
            const Color(0xFFFDE293), ink),
      if (works != null) _trafficStrip(works, along, Texts.roadworks, warnAmber, ink),
    ].take(_maxStrips).toList();
    if (strips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in strips) Padding(padding: const EdgeInsets.only(bottom: 4), child: s),
        ],
      ),
    );
  }

  Widget _trafficStrip(
      RouteTrafficEvent r, double along, String title, Color fill, Color textColor) {
    final distance = r.alongStart - along;
    final detail = [
      r.event.road,
      distance > 0 ? '${formatDistance(distance)} voraus' : 'jetzt',
    ].join(', ');
    return GestureDetector(
      onTap: () => onOpen(r),
      child: _strip(TrafficSymbol(kind: r.event.kind, size: 28), title, fill, textColor,
          detail: detail,
          onClose: () => controller.traffic.dismiss(r.event.id)),
    );
  }

  Widget _strip(Widget icon, String text, Color fill, Color textColor,
      {String? detail, VoidCallback? onClose}) {
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(12),
      elevation: 3,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: Row(children: [
            icon,
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(text,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: textColor)),
                  if (detail != null) Text(detail, style: TextStyle(fontSize: 14, color: textColor)),
                ],
              ),
            ),
            if (onClose != null)
              IconButton(
                icon: Icon(Icons.close, color: textColor),
                tooltip: Texts.close,
                onPressed: onClose,
              )
            else
              const SizedBox(width: 10),
          ]),
        ),
      ),
    );
  }
}
