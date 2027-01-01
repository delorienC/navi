import 'package:material_ui/material_ui.dart';

import '../logic/road_data.dart';
import '../services/format.dart';
import '../services/road_data/state_info.dart';
import '../texts_road_data.dart';
import 'app_theme.dart';
import 'map_menu.dart';
import 'road_data_questions.dart';
import 'road_data_whole.dart';

/// The page with all states: what is on the phone, load and delete. Where
/// nothing can be loaded it has only the states on the phone, to delete them.
class RoadDataPage extends StatelessWidget {
  const RoadDataPage({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const RoadDataPage()));

  @override
  Widget build(BuildContext context) {
    final data = RoadData.instance;
    return Scaffold(
      appBar: AppBar(title: const Text(RoadDataTexts.title)),
      body: ListenableBuilder(
        listenable: data,
        builder: (context, _) {
          final states = [
            if (data.enabled)
              ...data.states
            else
              for (final id in data.present.keys) data.state(id) ?? StateInfo(id, id, 0, const []),
          ]..sort((a, b) => a.name.compareTo(b.name));
          final used = data.present.values.fold<int>(0, (a, s) => a + s.size);
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.paddingOf(context).bottom),
            children: [
              WholeCountry(data, used: used),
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
    // What cannot be loaded is not missing either.
    final whole = data.complete(s.id) || (!data.enabled && have != null);
    final size = whole ? have!.size : data.missingOf(s);
    final sizeText = size > 0 ? formatSize(size) : '?';
    final text = loading
        ? RoadDataTexts.loadingPercent(s.name, (data.progress * 100).floor())
        : waiting
        ? RoadDataTexts.stateWaiting(s.name, sizeText)
        : have == null
        ? RoadDataTexts.stateNotLoaded(s.name, sizeText)
        : !whole
        ? RoadDataTexts.stateMapMissing(s.name, sizeText)
        : !data.complete(s.id)
        ? RoadDataTexts.stateNoMap(s.name, sizeText)
        : RoadDataTexts.stateLoaded(s.name, sizeText, formatMonth(have.date));
    // While the whole country is loaded there is one place to stop it, above.
    final Widget? action = (loading || waiting) && data.wholeWanted
        ? null
        : loading || waiting
        ? IconButton(icon: const Icon(Icons.close), tooltip: RoadDataTexts.cancel, onPressed: data.cancel)
        : !whole
        ? _button(RoadDataTexts.load, () => _load(context, data, s.id))
        : _button(RoadDataTexts.delete, () => _delete(context, data, s));
    final large = MediaQuery.textScalerOf(context).scale(10) >= 13;
    // Two lines: the name, and under it what the sentence says about it.
    final state = text.startsWith('${s.name}: ') ? text.substring(s.name.length + 2) : text;
    return Semantics(
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 64),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Text(state, style: TextStyle(color: context.softTextColor)),
                  if (large && action != null)
                    Padding(padding: const EdgeInsets.only(top: 4, bottom: 8), child: action),
                ],
              ),
            ),
            if (!large)
              SizedBox(
                width: _actionWidth,
                child: action == null ? null : Center(child: action),
              ),
          ],
        ),
      ),
    );
  }

  static const _actionWidth = 104.0;

  Widget _button(String text, VoidCallback onTap) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(96, 56),
      padding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    onPressed: onTap,
    child: Text(text, maxLines: 1, softWrap: false),
  );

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
    final yes = await askRoadData(
      context,
      RoadDataTexts.deleteConfirmTitle(s.name),
      data.enabled ? RoadDataTexts.deleteConfirmBody : RoadDataTexts.deleteForGoodBody,
      RoadDataTexts.deleteConfirmYes,
    );
    if (yes) await data.delete(s.id);
  }
}

/// The last entry of the map menu, while there is something to load or delete.
List<MapMenuEntry> roadDataMenuEntries(BuildContext context) => [
  if (RoadData.instance.useful)
    MapMenuEntry(
      icon: Icons.download_for_offline_outlined,
      tooltip: RoadDataTexts.title,
      onTap: () => RoadDataPage.open(context),
    ),
];
