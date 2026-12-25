part of 'road_data.dart';

/// How long "… ist geladen" stays.
const _newsFor = Duration(seconds: 3);

/// How long after a broken connection the next try starts: soon at first, the
/// connection is often back at once; later rarely.
const _retryAfter = [Duration(seconds: 2), Duration(seconds: 10), Duration(seconds: 60)];

/// One state after the other, never one twice.
mixin _Queue on ChangeNotifier {
  String get base;
  http.Client get client;
  RoadLibrary get library;
  DateTime Function() get now;
  PhoneNetwork get network;
  Future<void> scan();

  final queue = <String>[];
  final _updates = <String>{};

  /// The state being loaded, and how far it is (0 to 1).
  String? loading;
  double progress = 0;

  /// The last thing to tell, and about which state.
  ({RoadNews news, String? state})? news;

  bool _running = false, _stop = false, _closed = false;
  int _breaks = 0; // in a row, without anything arriving
  Timer? _newsTimer, _retry;
  Map<String, RemoteState>? _index;
  DateTime? _indexAt;

  /// The server's list, asked for at most once an hour.
  Future<Map<String, RemoteState>> index() async {
    final at = _indexAt;
    if (_index != null && at != null && now().difference(at) < const Duration(hours: 1)) return _index!;
    _index = await fetchIndex(client, base, ApiConfig.userAgent);
    _indexAt = now();
    return _index!;
  }

  /// Puts [ids] on the list, with [first] ahead of what waits already.
  Future<void> want(Iterable<String> ids, {bool first = false, bool update = false}) async {
    final added = ids.toSet().toList();
    if (added.isEmpty) return;
    if (update) _updates.addAll(added);
    if (first) {
      queue.removeWhere(added.contains);
      queue.insertAll(0, added);
    } else {
      queue.addAll(added.where((id) => !queue.contains(id)).toList());
    }
    await _remember();
    _changed();
    unawaited(_run());
  }

  /// Stops and forgets the list; what arrived is kept for the next time.
  Future<void> cancel() async {
    _stop = true;
    _retry?.cancel();
    queue.clear();
    _updates.clear();
    loading = null;
    _changed();
    await _remember();
  }

  Future<void> _remember() async =>
      (await SharedPreferences.getInstance()).setStringList('roadData.wanted', List.of(queue));

  void tell(RoadNews what, String? state) {
    news = (news: what, state: state);
    _newsTimer?.cancel();
    _newsTimer = Timer(_newsFor, () {
      news = null;
      _changed();
    });
    _changed();
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> _run() async {
    if (_running) return;
    _running = true;
    _retry?.cancel();
    var corrupt = 0;
    // The state whose file is loaded next is the first in the queue; a new
    // route may put another one in front, which then comes after this one.
    while (queue.isNotEmpty && !_closed) {
      _stop = false;
      final id = queue.first;
      try {
        final remote = (await index())[id];
        if (remote != null) await _load(remote);
        if (_stop) continue;
        final update = _updates.remove(id);
        queue.remove(id);
        loading = null;
        await _remember();
        if (remote != null) tell(update ? RoadNews.updated : RoadNews.done, id);
        corrupt = 0;
      } on CancelledDownload {
        continue;
      } on CorruptDownload {
        loading = null;
        _index = null; // the list may be newer than the one we have
        if (++corrupt < 2) {
          tell(RoadNews.corrupt, id);
          continue; // once more from the start
        }
        queue.remove(id);
        await _remember();
        tell(RoadNews.failed, id);
        corrupt = 0;
      } catch (_) {
        // no network or no room: what arrived is kept
        loading = null;
        _index = null;
        if (queue.isNotEmpty) {
          // A short break is not worth a message.
          if (_breaks > 0) tell(RoadNews.interrupted, id);
          final wait = _retryAfter[_breaks < _retryAfter.length ? _breaks : _retryAfter.length - 1];
          _breaks++;
          _retry = Timer(wait, () => unawaited(_run()));
        }
        break;
      }
    }
    loading = null;
    _running = false;
    _changed();
  }

  Future<void> _load(RemoteState remote) async {
    final folder = await library.folder;
    await network.noBackup(folder.path);
    if (_stop) return;
    loading = remote.id;
    progress = 0;
    _changed();
    var shown = 0;
    await downloadState(client, Uri.parse('$base/${remote.file}'), remote, folder, ApiConfig.userAgent,
        cancelled: () => _stop || _closed, onProgress: (bytes) {
      progress = bytes / remote.size;
      _breaks = 0;
      final percent = (progress * 100).floor();
      if (percent != shown) {
        shown = percent;
        _changed();
      }
    });
    await library.refresh();
    await scan();
  }

  @override
  void dispose() {
    _closed = true;
    _newsTimer?.cancel();
    _retry?.cancel();
    super.dispose();
  }
}
