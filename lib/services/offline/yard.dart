import 'graph.dart';
import 'roads.dart';

/// The roads around [node] if they lead nowhere, and how long they are: a yard
/// behind a gate, a car park, the end of a one-way road. Null if more than
/// [enough] stretches can be driven from there.
(Set<Road>, double)? yardAround(Graph g, int node, {int enough = 150}) {
  final seen = <int>{...g.out[node]}, open = [...seen];
  if (open.isEmpty) {
    final key = g.keyOfNode(node);
    bool here(Road r) => Iterable<int>.generate(r.length).any((i) => pointKey(r.lat[i], r.lon[i]) == key);
    return (
      {
        for (final r in g.set.roads)
          if (here(r)) r,
      },
      0,
    );
  }
  while (open.isNotEmpty) {
    for (final next in g.after(open.removeLast())) {
      if (seen.add(next)) open.add(next);
    }
    if (seen.length > enough) return null;
  }
  final links = {for (final e in seen) e >> 1};
  return ({for (final e in seen) g.road(e)}, links.fold(0.0, (m, l) => m + g.length(l * 2)));
}
