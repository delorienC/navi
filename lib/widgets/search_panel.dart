import 'package:material_ui/material_ui.dart';

import '../logic/navi_controller.dart';
import '../models.dart';
import '../services/format.dart';
import '../services/geo_math.dart';
import '../services/location_service.dart';
import '../texts.dart';
import '../texts_mic.dart';
import '../texts_offline.dart';
import '../texts_screen.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'road_data_page.dart';

/// Search field with the button to clear it.
class SearchField extends StatelessWidget {
  final NaviController controller;
  final TextEditingController text;
  final FocusNode focus;

  const SearchField({super.key, required this.controller, required this.text, required this.focus});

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
              decoration: const InputDecoration(hintText: ScreenTexts.searchHint, border: InputBorder.none),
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
              tooltip: Texts.clearHistoryYes,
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

  /// With less room than this above the keyboard, a hit takes one line and the
  /// note comes after the hits.
  static const _little = 150.0;

  @override
  Widget build(BuildContext context) {
    final returns = controller.plan.returns..look();
    // A saved way back alone is history, too: it must be possible to delete it.
    return ValueListenableBuilder(
      valueListenable: returns.kept,
      builder: (context, way, _) => LayoutBuilder(builder: (context, box) => _list(context, box.maxHeight, way)),
    );
  }

  Widget _list(BuildContext context, double room, bool wayBack) {
    final little = room < _little;
    final s = controller.search;
    final items = <Widget>[];
    if (s.query.trim().length < 2) {
      if (s.home != null) {
        items.add(_tile(context, s.home!, icon: Icons.home, title: ScreenTexts.home, oneLine: little));
      }
      if (s.work != null) {
        items.add(_tile(context, s.work!, icon: Icons.work, title: ScreenTexts.work, oneLine: little));
      }
      for (final p in s.recent) {
        items.add(_tile(context, p, icon: Icons.history, oneLine: little));
      }
      if (items.isEmpty) {
        items.add(
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text(ScreenTexts.searchPrompt),
            subtitle: Text(ScreenTexts.searchTip),
          ),
        );
      }
      if (s.recent.isNotEmpty || wayBack) items.add(_clearHistory(context));
    } else if (s.error != null && s.results.isEmpty) {
      items.add(
        ListTile(
          leading: Icon(s.noState ? Icons.download_for_offline_outlined : Icons.search_off),
          title: Text(s.error!),
          trailing: s.noState ? const Icon(Icons.chevron_right) : null,
          onTap: s.noState ? () => RoadDataPage.open(context) : null,
        ),
      );
    } else {
      final me = controller.me;
      final note = !s.offline
          ? null
          : Semantics(
              label: s.noHouses ? OfflineTexts.searchNoHousesSemantics : OfflineTexts.searchOfflineSemantics,
              excludeSemantics: true,
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.cloud_off),
                title: Text(s.noHouses ? OfflineTexts.searchNoHouses : OfflineTexts.searchOfflineNote),
              ),
            );
      if (note != null && !little) items.add(note);
      for (final p in s.results) {
        final d = me == null ? null : distanceMeters(me, p.location);
        items.add(_tile(context, p, icon: _sign(p), trailing: d == null ? null : formatDistance(d), oneLine: little));
      }
      if (note != null && little) items.add(note);
    }
    final free = MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom;
    return Container(
      margin: EdgeInsets.only(top: little ? 0 : 8),
      constraints: BoxConstraints(maxHeight: little ? room : free * 0.55),
      child: Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        color: context.panelColor,
        clipBehavior: Clip.antiAlias,
        child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: items),
      ),
    );
  }

  static IconData _sign(Place p) => switch (p.sign) {
    PlaceSign.home => Icons.home,
    PlaceSign.work => Icons.work,
    PlaceSign.saved => Icons.history,
    PlaceSign.town => Icons.location_city,
    PlaceSign.street => Icons.signpost,
    null => Icons.place,
  };

  Widget _tile(
    BuildContext context,
    Place p, {
    required IconData icon,
    String? title,
    String? trailing,
    bool oneLine = false,
  }) {
    return ListTile(
      minTileHeight: oneLine ? 48 : null,
      minVerticalPadding: oneLine ? 0 : null,
      leading: CircleAvatar(
        radius: oneLine ? 16 : null,
        backgroundColor: context.lineColor,
        child: Icon(icon, color: context.softTextColor, size: 20),
      ),
      title: Text(
        oneLine ? OfflineTexts.oneLine(title ?? p.name, title == null ? p.subtitle : p.name) : title ?? p.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: oneLine
          ? null
          : Text(
              title != null ? p.name : p.subtitle,
              maxLines: MediaQuery.textScalerOf(context).scale(10) >= 13 ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: trailing == null ? null : Text(trailing, style: TextStyle(color: context.softTextColor, fontSize: 14)),
      onTap: () => controller.selectPlace(p),
    );
  }

  /// At the end of the list, so it is not hit by mistake when choosing a place.
  Widget _clearHistory(BuildContext context) {
    return Column(
      children: [
        Divider(height: 1, color: context.lineColor),
        ListTile(
          minTileHeight: 56,
          leading: Icon(Icons.delete_outline, color: context.softTextColor),
          title: Text(Texts.clearHistoryButton, style: TextStyle(fontSize: 16, color: context.softTextColor)),
          onTap: () => confirmClearHistory(context, controller),
        ),
      ],
    );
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
            backgroundColor: dialog.isDark ? const Color(0xFF5F6368) : stopButton,
            minimumSize: const Size(64, 48),
          ),
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text(Texts.clearHistoryYes),
        ),
      ],
    ),
  );
  if (yes != true) return;
  final gone = await controller.clearHistory();
  messenger.showSnackBar(
    SnackBar(
      content: Text(gone ? Texts.clearHistoryDone : Texts.clearHistoryFailed),
      duration: const Duration(seconds: 3),
    ),
  );
}

/// Explains why there is no position and offers the fix.
class LocationHint extends StatelessWidget {
  final NaviController controller;

  const LocationHint({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final (text, action, onTap) = switch (c.access!) {
      LocationAccess.serviceOff => (ScreenTexts.serviceOff, ScreenTexts.switchOn, c.openLocationSettings),
      LocationAccess.deniedForever => (ScreenTexts.accessDenied, ScreenTexts.settings, c.openAppSettings),
      _ => (ScreenTexts.accessNeeded, MicTexts.permissionYes, c.startLocation),
    };
    return Container(
      margin: const EdgeInsets.only(top: 8),
      child: Material(
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        color: context.isDark ? const Color(0xFF3E2E12) : const Color(0xFFFFF4E5),
        child: ListTile(
          leading: Icon(Icons.location_off, color: context.isDark ? const Color(0xFFFFB74D) : Colors.orange),
          title: Text(text, style: context.isDark ? const TextStyle(color: Color(0xFFFFD9A0)) : null),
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

  /// Whether the list is shown; the round buttons would lie on it.
  static bool listOpen(NaviController c, FocusNode focus) =>
      c.dest == null && (focus.hasFocus || c.search.results.isNotEmpty || c.search.error != null);

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final open = listOpen(c, focus);
    // Lying down, the keyboard leaves room for the list only.
    final media = MediaQuery.of(context);
    final crowded = open && media.viewInsets.bottom > 0 && media.size.width > media.size.height;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchField(controller: c, text: text, focus: focus),
        if (open) Flexible(child: SearchList(controller: c)),
        if (!crowded && c.access != null && c.access != LocationAccess.granted) LocationHint(controller: c),
      ],
    );
  }
}
