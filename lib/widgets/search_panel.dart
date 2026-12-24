import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../services/format.dart';
import '../services/geo_math.dart';
import '../services/location_service.dart';
import '../texts.dart';
import '../texts_offline.dart';
import 'app_theme.dart';
import 'palette.dart';

/// Search field with the button to clear it.
class SearchField extends StatelessWidget {
  final NaviController controller;
  final TextEditingController text;
  final FocusNode focus;

  const SearchField({
    super.key,
    required this.controller,
    required this.text,
    required this.focus,
  });

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(28),
      color: context.panelColor,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(c.dest != null ? Icons.place : Icons.search, color: context.softTextColor),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: text,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Hier suchen',
                border: InputBorder.none,
              ),
              onTap: c.reopenSearch,
              onChanged: c.search.onChanged,
              onSubmitted: c.submitSearch,
            ),
          ),
          if (c.search.searching)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          if (c.search.query.isNotEmpty || c.dest != null)
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Löschen',
              onPressed: c.dest != null ? c.closeDestination : c.search.clear,
            ),
        ],
      ),
    );
  }
}

/// Hits, or home, work and the history while nothing is typed.
class SearchList extends StatelessWidget {
  final NaviController controller;

  const SearchList({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final s = controller.search;
    final items = <Widget>[];
    if (s.query.trim().length < 2) {
      if (s.home != null) items.add(_tile(context, s.home!, icon: Icons.home, title: 'Zuhause'));
      if (s.work != null) items.add(_tile(context, s.work!, icon: Icons.work, title: 'Arbeit'));
      for (final p in s.recent) {
        items.add(_tile(context, p, icon: Icons.history));
      }
      if (items.isEmpty) {
        items.add(const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text('Adresse, Ort oder Geschäft eingeben'),
          subtitle: Text('Tipp: Lange auf die Karte drücken setzt ein Ziel.'),
        ));
      }
      if (s.recent.isNotEmpty) items.add(_clearHistory(context));
    } else if (s.error != null && s.results.isEmpty) {
      items.add(ListTile(leading: const Icon(Icons.search_off), title: Text(s.error!)));
    } else {
      final me = controller.me;
      if (s.offline) {
        items.add(Semantics(
          label: OfflineTexts.searchOfflineSemantics,
          excludeSemantics: true,
          child: const ListTile(
            dense: true,
            leading: Icon(Icons.cloud_off),
            title: Text(OfflineTexts.searchOfflineNote),
          ),
        ));
      }
      for (final p in s.results) {
        final d = me == null ? null : distanceMeters(me, p.location);
        items.add(_tile(context, p, icon: Icons.place, trailing: d == null ? null : formatDistance(d)));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        color: context.panelColor,
        clipBehavior: Clip.antiAlias,
        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: items),
      ),
    );
  }

  Widget _tile(BuildContext context, Place p, {required IconData icon, String? title, String? trailing}) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: context.lineColor,
        child: Icon(icon, color: context.softTextColor, size: 20),
      ),
      title: Text(title ?? p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(title != null ? p.name : p.subtitle,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing == null
          ? null
          : Text(trailing, style: TextStyle(color: context.softTextColor, fontSize: 12)),
      onTap: () => controller.selectPlace(p),
    );
  }

  /// At the end of the list, so it is not hit by mistake when choosing a place.
  Widget _clearHistory(BuildContext context) {
    return Column(children: [
      Divider(height: 1, color: context.lineColor),
      ListTile(
        minTileHeight: 56,
        leading: Icon(Icons.delete_outline, color: context.softTextColor),
        title: Text(Texts.clearHistoryButton,
            style: TextStyle(fontSize: 16, color: context.softTextColor)),
        onTap: () => confirmClearHistory(context, controller),
      ),
    ]);
  }
}

/// Asks first, then deletes the history; home and work stay.
Future<void> confirmClearHistory(BuildContext context, NaviController controller) async {
  final messenger = ScaffoldMessenger.of(context);
  final yes = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text(Texts.clearHistoryTitle),
      content: const Text(Texts.clearHistoryBody),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text(Texts.clearHistoryNo),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: dialog.isDark ? const Color(0xFF5F6368) : stopButton, minimumSize: const Size(64, 48)),
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text(Texts.clearHistoryYes),
        ),
      ],
    ),
  );
  if (yes != true) return;
  await controller.search.clearHistory();
  messenger.showSnackBar(const SnackBar(
      content: Text(Texts.clearHistoryDone), duration: Duration(seconds: 3)));
}

/// Explains why there is no position and offers the fix.
class LocationHint extends StatelessWidget {
  final NaviController controller;

  const LocationHint({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final (text, action, onTap) = switch (c.access!) {
      LocationAccess.serviceOff => ('Standortdienste sind ausgeschaltet.', 'Einschalten', c.openLocationSettings),
      LocationAccess.deniedForever => ('Standortzugriff wurde verweigert.', 'Einstellungen', c.openAppSettings),
      _ => ('Die App braucht deinen Standort für die Navigation.', 'Erlauben', c.startLocation),
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: context.isDark ? const Color(0xFF3E2E12) : const Color(0xFFFFF4E5),
        child: ListTile(
          leading: Icon(Icons.location_off,
              color: context.isDark ? const Color(0xFFFFB74D) : Colors.orange),
          title: Text(text,
              style: context.isDark ? const TextStyle(color: Color(0xFFFFD9A0)) : null),
          trailing: TextButton(onPressed: onTap, child: Text(action)),
        ),
      ),
    );
  }
}

/// The search field with what belongs below it.
class SearchArea extends StatelessWidget {
  final NaviController controller;
  final TextEditingController text;
  final FocusNode focus;
  const SearchArea({super.key, required this.controller, required this.text, required this.focus});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final showList = focus.hasFocus || c.search.results.isNotEmpty || c.search.error != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SearchField(controller: c, text: text, focus: focus),
      if (showList && c.dest == null) SearchList(controller: c),
      if (c.access != null && c.access != LocationAccess.granted) LocationHint(controller: c),
    ]);
  }
}
