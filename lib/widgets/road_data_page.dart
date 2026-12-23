import 'package:material_ui/material_ui.dart';

import '../logic/road_data.dart';
import '../services/format.dart';
import '../services/road_data/state_info.dart';
import '../texts_road_data.dart';
import 'app_theme.dart';
import 'map_menu.dart';
import 'road_data_questions.dart';

/// The page with all states: what is on the phone, load and delete.
class RoadDataPage extends StatelessWidget {
  const RoadDataPage({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context, rootNavigator: true)
      .push(MaterialPageRoute<void>(builder: (_) => const RoadDataPage()));

  @override
  Widget build(BuildContext context) {
    final data = RoadData.instance;
    return Scaffold(
      appBar: AppBar(title: const Text(RoadDataTexts.title)),
      body: ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final states = [...data.states]..sort((a, b) {
              if (a.id == RoadData.shippedState) return -1;
              if (b.id == RoadData.shippedState) return 1;
              return a.name.compareTo(b.name);
            });
          final used = data.present.values.fold<int>(0, (a, s) => a + s.size);
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(context).bottom),
            children: [
              const Text(RoadDataTexts.intro),
              const SizedBox(height: 8),
              Text(RoadDataTexts.used(formatSize(used)), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              for (final s in states) _row(context, data, s),
            ],
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, RoadData data, StateInfo s) {
    final have = data.present[s.id];
    final loading = data.loading == s.id;
    final waiting = !loading && data.queue.contains(s.id);
    final size = have?.size ?? s.size;
    final sizeText = size > 0 ? formatSize(size) : '?';
    final text = loading
        ? RoadDataTexts.loadingPercent(s.name, (data.progress * 100).floor())
        : have == null
            ? RoadDataTexts.stateNotLoaded(s.name, sizeText)
            : have.shipped
                ? RoadDataTexts.stateInApp(s.name)
                : RoadDataTexts.stateLoaded(s.name, sizeText, formatMonth(have.date));
    final Widget? action = loading || waiting
        ? IconButton(icon: const Icon(Icons.close), tooltip: RoadDataTexts.cancel, onPressed: data.cancel)
        : have == null
            ? _button(RoadDataTexts.load, () => _load(context, data, s.id))
            : have.shipped
                ? null
                : _button(RoadDataTexts.delete, () => _delete(context, data, s));
    // Two lines (Susi): the name, and under it what the sentence says about it.
    final state = text.startsWith('${s.name}: ') ? text.substring(s.name.length + 2) : text;
    return Semantics(
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                Text(state, style: TextStyle(color: context.softTextColor)),
              ],
            ),
          ),
          SizedBox(width: _actionWidth, child: action == null ? null : Center(child: action)),
        ]),
      ),
    );
  }

  static const _actionWidth = 104.0;

  Widget _button(String text, VoidCallback onTap) => OutlinedButton(
      style: OutlinedButton.styleFrom(fixedSize: const Size(96, 56), padding: const EdgeInsets.symmetric(horizontal: 4)),
      onPressed: onTap,
      child: Text(text, maxLines: 1, softWrap: false));

  Future<void> _load(BuildContext context, RoadData data, String id) async {
    if (data.consent != true) {
      final yes = await Navigator.of(context, rootNavigator: true).push(roadDataConsentRoute(data, [id]));
      if (yes != true) return;
      data.question = [id];
      return data.answer(true);
    }
    await data.want([id], first: true);
  }

  Future<void> _delete(BuildContext context, RoadData data, StateInfo s) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(RoadDataTexts.deleteConfirmTitle(s.name)),
        content: const Text(RoadDataTexts.deleteConfirmBody),
        actions: [
          TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(96, 56)),
              onPressed: () => Navigator.pop(context, false),
              child: const Text(RoadDataTexts.deleteConfirmNo)),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(96, 56)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text(RoadDataTexts.deleteConfirmYes)),
        ],
      ),
    );
    if (yes == true) await data.delete(s.id);
  }
}

/// The last entry of the map menu, only while loading is on.
List<MapMenuEntry> roadDataMenuEntries(BuildContext context) => [
      if (RoadData.instance.enabled)
        MapMenuEntry(
          icon: Icons.download_for_offline_outlined,
          tooltip: RoadDataTexts.title,
          onTap: () => RoadDataPage.open(context),
        ),
    ];
