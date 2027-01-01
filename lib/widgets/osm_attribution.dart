import 'package:material_ui/material_ui.dart';

import '../logic/road_data.dart';
import '../services/format.dart';
import '../texts.dart';
import '../texts_caution.dart';
import '../texts_road_data.dart';
import '../texts_screen.dart';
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
            // Large letters make it higher, so nothing of it is cut off.
            constraints: const BoxConstraints(minHeight: 22),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: (context.isDark ? darkSurface : Colors.white).withValues(alpha: 0.88),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                withTraffic ? ScreenTexts.attributionShortTraffic : ScreenTexts.attributionShort,
                style: TextStyle(fontSize: 11, color: context.textColor),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The licence of the loaded road files (ODbL), while loading is on or a state is there.
List<Widget> _roadDataSource() {
  final data = RoadData.instance;
  if (!data.useful) return const [];
  final stand = {for (final s in data.present.values) formatMonth(s.date)}.join(', ');
  return [
    const SizedBox(height: 8),
    Semantics(
      label: RoadDataTexts.odblSemantics,
      excludeSemantics: true,
      child: Text(RoadDataTexts.odblLine.replaceFirst('{stand}', stand)),
    ),
    const SelectableText('https://opendatacommons.org/licenses/odbl/1-0/'),
  ];
}

/// Sources, licence link and the notice that everything comes without guarantee.
Future<void> showSourcesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text(ScreenTexts.sourcesTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('${Texts.attributionOsm} · ${ScreenTexts.otherSources}'),
            const SizedBox(height: 8),
            const Text(trafficAttribution),
            const SizedBox(height: 8),
            const Text(CautionTexts.source),
            const SizedBox(height: 8),
            const SelectableText('https://www.${Texts.copyrightLink}'),
            ..._roadDataSource(),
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
