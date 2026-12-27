import 'dart:typed_data';

import 'roads.dart';

/// Finds the points where roads are cut (the nodes) and numbers them. A table
/// of plain numbers: maps and sets of a million points take the phone seconds.
class SharedPoints {
  late final Int64List _keys;
  late final Int32List _node; // -1: a point of one road only
  late final int _mask;

  /// The key of every node, in the order of their numbers.
  late final List<int> keys;

  /// Nodes are the points two roads share, the ends of the roads and [more].
  SharedPoints(List<Road> roads, Iterable<int> more) {
    var total = more.length;
    for (final r in roads) {
      total += r.length;
    }
    var size = 1024;
    while (size < total * 3 ~/ 2) {
      size *= 2;
    }
    _mask = size - 1;
    _keys = Int64List(size)..fillRange(0, size, _empty);
    _node = Int32List(size)..fillRange(0, size, -1);
    final found = <int>[];
    void node(int slot) {
      if (_node[slot] >= 0) return;
      _node[slot] = found.length;
      found.add(_keys[slot]);
    }

    for (final key in more) {
      final slot = _slot(key);
      _keys[slot] = key;
      node(slot);
    }
    for (final r in roads) {
      for (var i = 0; i < r.length; i++) {
        final key = pointKey(r.lat[i], r.lon[i]), slot = _slot(key);
        final again = _keys[slot] == key;
        _keys[slot] = key;
        if (again || i == 0 || i == r.length - 1) node(slot);
      }
    }
    keys = found;
  }

  static const _empty = -1 << 62;

  /// Where [key] is, or the free place for it.
  int _slot(int key) {
    var slot = (key * 0x9E3779B97F4A7C1 >> 20) & _mask;
    while (_keys[slot] != _empty && _keys[slot] != key) {
      slot = (slot + 1) & _mask;
    }
    return slot;
  }

  /// The number of the node at [key], -1 if the roads are not cut there.
  int nodeAt(int key) => _node[_slot(key)];
}
