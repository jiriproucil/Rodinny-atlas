import 'model.dart';

enum ParentSide { paternal, maternal }

class TreeAncestry {
  TreeAncestry(this._data) {
    for (final family in _data.families) {
      for (final child in family.children.keys) {
        if (!_data.people.containsKey(child)) continue;
        for (final parent in family.parents) {
          if (parent != child && _data.people.containsKey(parent)) {
            (_parents[child] ??= {}).add(parent);
          }
        }
      }
    }
  }

  final Atlas _data;
  final _parents = <String, Set<String>>{};
  late final _depth = _ancestorDepths();

  ParentSide? sideOf(String id) => switch (_data.people[id]?.sex) {
    'M' => ParentSide.paternal,
    'F' => ParentSide.maternal,
    _ => null,
  };

  // Family order isn't a parent role. Keep all recorded parents of each
  // kind, including separate links and parents with unknown sex.
  List<String> parentsOf(String id, [ParentSide? side]) {
    final parents = _parents[id];
    if (parents == null) return const [];
    return [
      for (final role in const [...ParentSide.values, null])
        if (side == null || role == side)
          for (final parent in parents)
            if (sideOf(parent) == role) parent,
    ];
  }

  Set<String> ancestors(String root, [ParentSide? side]) {
    if (!_data.people.containsKey(root)) return {};
    final seen = {root};
    final pending = [root];
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      for (final parent in parentsOf(id, side)) {
        if (seen.add(parent)) pending.add(parent);
      }
    }
    return seen;
  }

  String? defaultRoot([Iterable<String>? candidates]) {
    String? best;
    for (final id in candidates ?? _data.people.keys) {
      if (!_data.people.containsKey(id)) continue;
      if (best == null || _depth[id]! > _depth[best]!) best = id;
    }
    return best;
  }

  // Propagate the longest known ancestry once per edge, even when multiple
  // branches share an ancestor. Cycles cannot keep the queue running.
  Map<String, int> _ancestorDepths() {
    final depth = {for (final id in _data.people.keys) id: 0};
    final children = <String, List<String>>{};
    final remaining = <String, int>{};
    for (final entry in _parents.entries) {
      remaining[entry.key] = entry.value.length;
      for (final parent in entry.value) {
        (children[parent] ??= []).add(entry.key);
      }
    }
    final ready = [
      for (final id in depth.keys)
        if (!remaining.containsKey(id)) id,
    ];
    while (ready.isNotEmpty) {
      final parent = ready.removeLast();
      final next = depth[parent]! + 1;
      for (final child in children[parent] ?? const <String>[]) {
        if (next > depth[child]!) depth[child] = next;
        remaining[child] = remaining[child]! - 1;
        if (remaining[child] == 0) ready.add(child);
      }
    }
    return depth;
  }
}
