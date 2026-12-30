import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../logic/road_data.dart';
import '../services/format.dart';
import '../services/keep_awake.dart';
import '../texts_road_data.dart';
import 'app_theme.dart';
import 'road_data_questions.dart';

/// Above the list of states: loads the whole country, shows how
/// far it is, and deletes everything. All three looks are equally high.
class WholeCountry extends StatefulWidget {
  final RoadData data;

  /// Bytes on the phone.
  final int used;
  const WholeCountry(this.data, {super.key, required this.used});

  @override
  State<WholeCountry> createState() => _WholeCountryState();
}

class _WholeCountryState extends State<WholeCountry> {
  final _awake = KeepAwake();
  bool _holding = false, _wanted = false;

  RoadData get _data => widget.data;

  @override
  void dispose() {
    _wanted = false;
    if (_holding) unawaited(_awake.set(false));
    super.dispose();
  }

  /// The screen stays on while the whole country is loaded: a sleeping phone
  /// stops loading. Something else that keeps it on is left alone.
  Future<void> _hold(bool on) async {
    if (on == _wanted) return;
    _wanted = on;
    if (on) {
      if (await _awake.held || !_wanted) return;
      _holding = true;
      await _awake.set(true);
    } else if (_holding) {
      _holding = false;
      await _awake.set(false);
    }
  }

  Future<void> _load() async {
    final ids = _data.missing, size = formatSize(_data.missingSize);
    if (_data.consent != true) {
      final yes = await Navigator.of(context, rootNavigator: true).push(roadDataConsentRoute(_data, ids));
      if (yes != true) return;
    }
    if (!await _data.network.unmetered()) {
      if (!mounted) return;
      if (!await askRoadData(
        context,
        RoadDataTexts.mobileTitle,
        RoadDataTexts.mobileBody(size),
        RoadDataTexts.mobileYes,
      )) {
        return;
      }
    }
    if (_data.consent == true) return _data.want(ids);
    _data.question = ids;
    await _data.answer(true);
  }

  Future<void> _delete() async {
    final yes = await askRoadData(
      context,
      RoadDataTexts.deleteAllTitle,
      _data.enabled
          ? RoadDataTexts.deleteAllBody(formatSize(widget.used))
          : RoadDataTexts.deleteAllForGoodBody(formatSize(widget.used)),
      RoadDataTexts.deleteAll,
    );
    if (!yes) return;
    await _data.deleteAll();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text(RoadDataTexts.allDeletedBanner)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_data.enabled) return _onlyDelete();
    final running = _data.wholeWanted, there = _data.states.isNotEmpty && _data.missing.isEmpty;
    unawaited(_hold(running));
    // With large letters the introduction would push the button off the screen.
    final large = MediaQuery.textScalerOf(context).scale(10) >= 13;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!large) const Padding(padding: EdgeInsets.only(bottom: 12), child: Text(RoadDataTexts.intro)),
        IndexedStack(
          index: running ? 1 : (there ? 2 : 0),
          sizing: StackFit.passthrough,
          alignment: Alignment.centerLeft,
          children: [_button(), _progress(), _all(context)],
        ),
        const SizedBox(height: 8),
        Text(RoadDataTexts.allHint, style: TextStyle(fontSize: 13, color: context.softTextColor)),
        if (large) const Padding(padding: EdgeInsets.only(top: 12), child: Text(RoadDataTexts.intro)),
        const SizedBox(height: 8),
        _used(),
      ],
    );
  }

  /// Where nothing can be loaded: why, and what is still on the phone.
  Widget _onlyDelete() {
    final some = _data.present.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(some ? RoadDataTexts.onlyDelete : RoadDataTexts.onlyDeleteEmpty),
        if (some) ...[const SizedBox(height: 8), _used()],
      ],
    );
  }

  /// The room taken on the phone, and the button to free all of it.
  Widget _used() => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(RoadDataTexts.used(formatSize(widget.used)), style: const TextStyle(fontWeight: FontWeight.w600)),
        Visibility(
          visible: _data.present.isNotEmpty && _data.queue.isEmpty,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Semantics(
            container: true,
            label: RoadDataTexts.deleteAllSemantics,
            button: true,
            excludeSemantics: true,
            onTap: _delete,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(96, 48)),
              onPressed: _delete,
              child: const Text(RoadDataTexts.deleteAll),
            ),
          ),
        ),
      ],
    ),
  );

  static const _least = BoxConstraints(minHeight: 56);

  Widget _button() {
    final size = formatSize(_data.missingSize), some = _data.present.isNotEmpty;
    return Semantics(
      container: true,
      label: some ? RoadDataTexts.loadRestSemantics(size) : RoadDataTexts.loadAllSemantics(size),
      button: true,
      excludeSemantics: true,
      onTap: _load,
      child: FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: _load,
        child: Text(some ? RoadDataTexts.loadRest(size) : RoadDataTexts.loadAll(size), textAlign: TextAlign.center),
      ),
    );
  }

  Widget _progress() {
    final land = _data.nameOf(_data.loading ?? _data.queue.firstOrNull ?? ''),
        done = _data.states.length - _data.missing.length;
    return ConstrainedBox(
      constraints: _least,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              label: RoadDataTexts.allLoadingSemantics(land, done),
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    RoadDataTexts.allLoadingTitle,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    RoadDataTexts.allLoadingDetail(land, (_data.progress * 100).floor(), done),
                    style: const TextStyle(fontSize: 14),
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(value: _data.wholeProgress, minHeight: 6),
                ],
              ),
            ),
          ),
          Semantics(
            container: true,
            label: RoadDataTexts.cancelAllSemantics,
            button: true,
            excludeSemantics: true,
            onTap: _data.cancel,
            child: IconButton(icon: const Icon(Icons.close), tooltip: RoadDataTexts.cancel, onPressed: _data.cancel),
          ),
        ],
      ),
    );
  }

  Widget _all(BuildContext context) => ConstrainedBox(
    constraints: _least,
    child: Row(
      children: [
        Icon(Icons.check_circle, size: 24, color: context.etaColor),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(RoadDataTexts.allLoaded, style: TextStyle(fontWeight: FontWeight.w600)),
        ),
      ],
    ),
  );
}
