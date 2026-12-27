import 'package:material_ui/material_ui.dart';

import '../logic/road_data.dart';
import '../services/format.dart';
import '../texts_road_data.dart';
import 'osm_attribution.dart';
import 'palette.dart';

const _button = Size(120, 56);

/// Two of these fit side by side in a dialog on a narrow phone.
const _narrow = Size(96, 56);

/// The question before the first load, a sheet from the bottom. True: load;
/// false: do not; null: closed without an answer.
ModalBottomSheetRoute<bool> roadDataConsentRoute(RoadData data, List<String> ids) {
  final size = ids.fold<int>(
    0,
    (a, id) =>
        a +
        switch (data.state(id)) {
          null => 0,
          final s => data.missingOf(s),
        },
  );
  return ModalBottomSheetRoute<bool>(
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(RoadDataTexts.consentTitle, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            Text(
              '${ids.length > 1 && ids.length == data.missing.length ? RoadDataTexts.whole : ids.map(data.nameOf).join(', ')}${size > 0 ? ' · ${formatSize(size)}' : ''}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            const Text(RoadDataTexts.consentBody),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(minimumSize: _button, padding: EdgeInsets.zero),
                onPressed: () => showSourcesDialog(context),
                child: const Text(RoadDataTexts.odblLinkLabel),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: _button),
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text(RoadDataTexts.consentNo),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: _button,
                    backgroundColor: navGreen,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text(RoadDataTexts.consentYes),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// A question with two answers; true for [yes].
Future<bool> askRoadData(BuildContext context, String title, String body, String yes) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: _narrow),
            onPressed: () => Navigator.pop(context, false),
            child: const Text(RoadDataTexts.deleteConfirmNo),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: _narrow),
            onPressed: () => Navigator.pop(context, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// A newer version, suggested only (no Wi-Fi). True: load.
DialogRoute<bool> roadDataUpdateRoute(BuildContext context, RoadData data, List<String> ids) {
  final size = ids.fold<int>(0, (a, id) => a + (data.present[id]?.size ?? 0));
  return DialogRoute<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(RoadDataTexts.updateAvailable(ids.map(data.nameOf).join(', '))),
      content: Text('${RoadDataTexts.updateSizeNote(formatSize(size))}\n${RoadDataTexts.updateWifiNote}'),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: _narrow),
          onPressed: () => Navigator.pop(context, false),
          child: const Text(RoadDataTexts.updateLater),
        ),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: _narrow),
          onPressed: () => Navigator.pop(context, true),
          child: const Text(RoadDataTexts.updateYes),
        ),
      ],
    ),
  );
}
