import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../logic/auto_close.dart';
import '../texts.dart';
import 'app_theme.dart';
import 'palette.dart';
import 'round_button.dart';

/// One round button in the menu on the map.
class MapMenuEntry {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  /// Null: the tooltip is read.
  final String? semantics;

  /// True for the sound: it only switches, so the menu stays open. The other
  /// entries open windows of their own and close the menu.
  final bool keepOpen;

  /// Non-null: the entry is a switch and shows this state beside its text.
  final bool? on;

  /// False: greyed out and without effect; [note] says why.
  final bool enabled;

  /// A second, smaller line under the tooltip (what the switch does).
  final String? note;

  const MapMenuEntry({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.semantics,
    this.keepOpen = false,
    this.on,
    this.note,
    this.enabled = true,
  });
}

/// The one button on the map that holds the round buttons: a tap opens them
/// downwards, a second tap or five minutes close them again ([state] holds
/// the time and can be given another one in tests). Each entry is a round
/// button with a text pill beside it.
class MapMenu extends StatefulWidget {
  final AutoClose state;
  final List<MapMenuEntry> entries;

  /// The menu stands at the right edge (portrait): the texts are left of the
  /// buttons.
  final bool mirrored;

  /// Room for the open entries, so they end above what must stay free; they
  /// scroll in it. Null: nearly the whole screen.
  final double? maxHeight;

  /// Size of the buttons in dp; 56 and more is easy to hit in the car.
  static const size = 56.0;

  const MapMenu({super.key, required this.state, required this.entries, this.mirrored = false, this.maxHeight});

  @override
  State<MapMenu> createState() => _MapMenuState();
}

class _MapMenuState extends State<MapMenu> {
  static const size = MapMenu.size;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  AutoClose get state => widget.state;
  List<MapMenuEntry> get entries => widget.entries;

  /// Any window opened over the map (picker, dialog, sheet) covers the menu:
  /// it closes as soon as the map is no longer the top route. The route
  /// tells its dependents when that changes.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context)?.isCurrent == false) state.close();
  }

  void _toggle(BuildContext context) {
    state.toggle();
    SemanticsService.sendAnnouncement(
      View.of(context),
      state.open ? Texts.menuOpenedAnnouncement : Texts.menuClosedAnnouncement,
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final open = state.open;
        final side = widget.mirrored ? CrossAxisAlignment.end : CrossAxisAlignment.start;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: side,
          children: [
            Semantics(
              label: open ? Texts.menuCloseSemantics : Texts.menuOpenSemantics,
              excludeSemantics: true,
              button: true,
              expanded: open,
              onTap: () => _toggle(context),
              child: RoundButton(
                key: const ValueKey('map-menu-toggle'),
                icon: open ? Icons.close : Icons.menu,
                tooltip: open ? Texts.menuCloseSemantics : Texts.menuOpen,
                onTap: () => _toggle(context),
                diameter: size,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 150),
              alignment: widget.mirrored ? Alignment.topRight : Alignment.topLeft,
              child: !open
                  ? const SizedBox(width: size)
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: widget.maxHeight ?? MediaQuery.sizeOf(context).height - 2 * size,
                      ),
                      // Always visible while there is more than fits.
                      child: RawScrollbar(
                        controller: _scroll,
                        thumbVisibility: true,
                        thickness: 6,
                        radius: const Radius.circular(3),
                        thumbColor: context.isDark ? const Color(0xFFBDC1C6) : stopButton,
                        scrollbarOrientation: widget.mirrored ? ScrollbarOrientation.left : ScrollbarOrientation.right,
                        child: SingleChildScrollView(
                          controller: _scroll,
                          child: Column(
                            crossAxisAlignment: side,
                            children: [for (final e in entries) _entry(context, e)],
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  /// Button first at the left edge, last at the right edge.
  List<Widget> _sides(List<Widget> children) => widget.mirrored ? children.reversed.toList() : children;

  Widget _entry(BuildContext context, MapMenuEntry e) {
    void tap() {
      if (!e.enabled) return;
      if (e.keepOpen) {
        state.openNow(); // using it keeps it open for another five minutes
      } else {
        state.close();
      }
      e.onTap();
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        label: e.semantics ?? e.tooltip,
        excludeSemantics: true,
        button: true,
        enabled: e.enabled,
        onTap: tap,
        child: Opacity(
          opacity: e.enabled ? 1 : 0.55,
          child: InkWell(
            borderRadius: BorderRadius.circular(size / 2),
            onTap: tap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: size),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: _sides([
                  IgnorePointer(
                    child: RoundButton(icon: e.icon, tooltip: '', onTap: () {}, diameter: size),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (MediaQuery.sizeOf(context).width - size - 8 - 12 - 16).clamp(80.0, 280.0),
                      ),
                      child: Material(
                        elevation: 2,
                        color: context.panelColor,
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          // A switch stands at the end, also beside a long note.
                          alignment: e.on == null ? Alignment.center : Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      e.tooltip,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 16, color: context.textColor),
                                    ),
                                    if (e.note != null)
                                      Text(
                                        e.note!,
                                        maxLines: 3,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 12, color: context.textColor),
                                      ),
                                  ],
                                ),
                              ),
                              if (e.on != null)
                                IgnorePointer(
                                  child: Switch(value: e.on!, onChanged: (_) {}),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
