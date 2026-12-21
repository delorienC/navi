import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../services/format.dart';
import '../services/geo_math.dart';
import '../services/location_service.dart';
import '../texts.dart';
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
      color: Colors.white,
      child: Row(
        children: [
          const SizedBox(width: 16),
          Icon(c.dest != null ? Icons.place : Icons.search, color: Colors.black54),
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
      if (s.home != null) items.add(_tile(s.home!, icon: Icons.home, title: 'Zuhause'));
      if (s.work != null) items.add(_tile(s.work!, icon: Icons.work, title: 'Arbeit'));
      for (final p in s.recent) {
        items.add(_tile(p, icon: Icons.history));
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
      for (final p in s.results) {
        final d = me == null ? null : distanceMeters(me, p.location);
        items.add(_tile(p, icon: Icons.place, trailing: d == null ? null : formatDistance(d)));
      }
    }
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.55),
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: items),
      ),
    );
  }

  Widget _tile(Place p, {required IconData icon, String? title, String? trailing}) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFE8EAED),
        child: Icon(icon, color: Colors.black54, size: 20),
      ),
      title: Text(title ?? p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(title != null ? p.name : p.subtitle,
          maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: trailing == null
          ? null
          : Text(trailing, style: const TextStyle(color: Colors.black54, fontSize: 12)),
      onTap: () => controller.selectPlace(p),
    );
  }

  /// At the end of the list, so it is not hit by mistake when choosing a place.
  Widget _clearHistory(BuildContext context) {
    return Column(children: [
      const Divider(height: 1, color: Color(0xFFE8EAED)),
      ListTile(
        minTileHeight: 56,
        leading: const Icon(Icons.delete_outline, color: neutralGrey),
        title: const Text(Texts.clearHistoryButton,
            style: TextStyle(fontSize: 16, color: neutralGrey)),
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
              backgroundColor: stopButton, minimumSize: const Size(64, 48)),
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
        color: const Color(0xFFFFF4E5),
        child: ListTile(
          leading: const Icon(Icons.location_off, color: Colors.orange),
          title: Text(text),
          trailing: TextButton(onPressed: onTap, child: Text(action)),
        ),
      ),
    );
  }
}
