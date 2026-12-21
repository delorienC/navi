import 'package:material_ui/material_ui.dart';

import '../texts.dart';
import '../traffic_models.dart';
import 'app_theme.dart';

/// "© OpenStreetMap" in a small capsule, always above the other widgets. Tapping
/// it opens the sources and the notice.
class OsmAttribution extends StatelessWidget {
  final bool withTraffic;

  const OsmAttribution({super.key, this.withTraffic = false});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showSourcesDialog(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          alignment: Alignment.bottomLeft,
          widthFactor: 1,
          heightFactor: 1,
          child: Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (context.isDark ? darkSurface : Colors.white).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(
              withTraffic ? '© OpenStreetMap · Autobahn GmbH' : '© OpenStreetMap',
              style: TextStyle(fontSize: 11, color: context.textColor),
            ),
          ),
        ),
      ),
    );
  }
}

/// Sources, licence link and the notice that everything comes without guarantee.
Future<void> showSourcesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Quellen und Hinweise'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('${Texts.attributionOsm} · Routing: OSRM/FOSSGIS · Suche: Photon/Nominatim'),
            const SizedBox(height: 8),
            const Text(trafficAttribution),
            const SizedBox(height: 8),
            const SelectableText('https://www.${Texts.copyrightLink}'),
            const SizedBox(height: 12),
            const Text(Texts.disclaimer),
          ],
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => Navigator.pop(dialog),
          child: const Text(Texts.close),
        ),
      ],
    ),
  );
}
