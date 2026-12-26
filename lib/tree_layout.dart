part of 'tree.dart';

const _partnerStep = cardWidth + 22;
const _clearance = 12.0;

class FamilyPath {
  FamilyPath(this.family, this.index) : _ink = index % treeLinkColors.length;
  final Family family;
  final int index;
  int _ink;
  int get colorIndex => _ink;
  final segments = <(Offset, Offset)>[];
  final joints = <Offset>[];
  late final Path path = _screenPath();
  late final Rect bounds = _segmentBounds().inflate(4);

  void line(Offset a, Offset b) => segments.add((a, b));

  Path _screenPath() {
    final result = Path();
    for (final (a, b) in segments) {
      result.moveTo(a.dx, a.dy);
      result.lineTo(b.dx, b.dy);
    }
    return result;
  }

  Rect _segmentBounds() {
    Rect? result;
    for (final (a, b) in segments) {
      final segment = Rect.fromPoints(a, b);
      result = result?.expandToInclude(segment) ?? segment;
    }
    return result ?? Rect.zero;
  }
}

class _Pin {
  _Pin(this.x, this.row, this.parent, this.kind);
  final double x;
  final int row;
  final bool parent;
  final String kind;
  int get gap => parent ? row + 1 : row;
}

class _Rail {
  _Rail(this.link, this.pins, this.incoming, this.outgoing) {
    final xs = [for (final p in pins) p.x, ?incoming, ?outgoing];
    left = xs.reduce(math.min);
    right = xs.reduce(math.max);
  }
  final FamilyPath link;
  final List<_Pin> pins;
  final double? incoming, outgoing;
  late final double left, right;
  double track = 0;
  late double y;

  bool get through => pins.isEmpty && incoming == outgoing;

  // Crossings when this rail sits above the other. A straight through-line
  // has an incoming and outgoing stem and cannot be avoided by swapping.
  int crossingsAbove(_Rail other) =>
      _hits(other, true) + other._hits(this, false);

  int _hits(_Rail rail, bool parent) {
    var n = 0;
    final x = parent ? rail.incoming : rail.outgoing;
    if (x != null && x >= left && x <= right) n++;
    for (final p in rail.pins) {
      if (p.parent == parent && p.x >= left && p.x <= right) n++;
    }
    return n;
  }

  Iterable<double> stems(bool parents) sync* {
    for (final pin in pins) {
      if (pin.parent == parents) yield pin.x;
    }
    final trunk = parents ? incoming : outgoing;
    if (trunk != null) yield trunk;
  }
}

bool _rowClearsColumn(List<double> centers, double x) {
  // Keep through-lines out of the narrow gap between partners.
  const margin = _partnerStep / 2;
  var lo = 0, hi = centers.length;
  while (lo < hi) {
    final mid = (lo + hi) ~/ 2;
    if (centers[mid] < x - margin) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  return lo == centers.length || centers[lo] > x + margin;
}

// Each lane contains disjoint, left-to-right segments. A child stem crosses
// lanes below its own rail; a parent stem crosses lanes above it.
int _stemsCrossing(
  List<_Rail> from,
  List<_Rail> across, {
  required bool parents,
}) {
  var total = 0;
  for (final rail in from) {
    for (final x in rail.stems(parents)) {
      var lo = 0, hi = across.length;
      while (lo < hi) {
        final mid = (lo + hi) ~/ 2;
        if (across[mid].right < x) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      if (lo < across.length && across[lo].left <= x) total++;
    }
  }
  return total;
}

const _maxRefineRows = 11;

// A free column between the cards may still cut across other families.
// Once every connection is known, compare nearby alternatives against
// both possible orders of each pair of rails. A crossing costs a detour
// of one card width out and back.
void _refineDetour(
  List<_Rail> rails,
  List<List<_Rail>> gaps,
  List<Set<int>> blocked,
  bool Function(int row, int lane, FamilyPath link) clearsCards,
  double right,
) {
  const pitch = _clearance;
  final start = rails.first.pins.first.gap;
  final end = rails.last.pins.first.gap;
  if (end - start > _maxRefineRows ||
      gaps.getRange(start, end + 1).any((gap) => gap.length > 80)) {
    return;
  }
  const crossingCost = 2 * cardWidth;
  final link = rails.first.link;
  double cost(_Rail rail, int gap) {
    var score = rail.right - rail.left;
    if (rail.incoming != null &&
        rail.outgoing != null &&
        rail.incoming != rail.outgoing) {
      score += 40;
    }
    for (final other in gaps[gap]) {
      if (other.link == link ||
          other.right < rail.left ||
          other.left > rail.right) {
        continue;
      }
      final crossings = math.min(
        rail.crossingsAbove(other),
        other.crossingsAbove(rail),
      );
      score += crossingCost * crossings;
    }
    return score;
  }

  for (var i = 0; i + 1 < rails.length; i++) {
    final gap = start + i;
    final a = rails[i], b = rails[i + 1];
    final old = a.outgoing!;
    if (old >= right) continue;
    final center = (old / pitch).round();
    var best = cost(a, gap) + cost(b, gap + 1);
    // A short, conflict-free run can stay where it is.
    if (best < crossingCost) continue;
    double? chosen;
    for (var n = 1; n <= 80; n++) {
      final lane = center + (n.isEven ? n ~/ 2 : -(n + 1) ~/ 2);
      final x = lane * pitch;
      if ((blocked[gap].contains(lane) && x != a.incoming) ||
          (blocked[gap + 1].contains(lane) && x != b.outgoing) ||
          !clearsCards(gap, lane, link)) {
        continue;
      }
      final score =
          cost(_Rail(link, a.pins, a.incoming, x), gap) +
          cost(_Rail(link, b.pins, x, b.outgoing), gap + 1);
      if (score < best) {
        best = score;
        chosen = x;
      }
    }
    if (chosen == null) continue;
    gaps[gap][gaps[gap].indexOf(a)] = rails[i] = _Rail(
      link,
      a.pins,
      a.incoming,
      chosen,
    );
    gaps[gap + 1][gaps[gap + 1].indexOf(b)] = rails[i + 1] = _Rail(
      link,
      b.pins,
      chosen,
      b.outgoing,
    );
    if (a.incoming != old) blocked[gap].remove(center);
    if (b.outgoing != old) blocked[gap + 1].remove(center);
    blocked[gap].add((chosen / pitch).round());
    blocked[gap + 1].add((chosen / pitch).round());
  }
}

// A shared track can be on the wrong side of another family at just one
// end. Move individual rails only if it reduces the number of crossings,
// then pack disjoint rails back together without reversing any overlap.
int? _orderRails(List<List<_Rail>> lanes, Iterable<_Rail> rails) {
  final order = lanes.expand((lane) => lane).toList();
  bool changed = false;
  for (final rail in rails) {
    final from = order.indexOf(rail);
    int target = from, best = 0;
    for (final dir in [-1, 1]) {
      var delta = 0;
      for (var i = from + dir; i >= 0 && i < order.length; i += dir) {
        final other = order[i];
        if (other.right < rail.left || other.left > rail.right) continue;
        delta +=
            dir * (other.crossingsAbove(rail) - rail.crossingsAbove(other));
        if (delta < best) {
          best = delta;
          target = i;
        }
      }
    }
    if (target != from) {
      order.removeAt(from);
      order.insert(target, rail);
      changed = true;
    }
  }
  if (changed) {
    var count = 0;
    final rank = <int>[];
    for (final (i, a) in order.indexed) {
      var level = 0;
      for (var j = 0; j < i; j++) {
        final b = order[j];
        if (b.right + _clearance < a.left || a.right + _clearance < b.left) {
          continue;
        }
        level = math.max(level, rank[j] + 1);
      }
      rank.add(level);
      count = math.max(count, level + 1);
    }
    if (count <= lanes.length + 2) {
      for (final (i, r) in order.indexed) {
        r.track = rank[i] - (count - 1) / 2;
      }
      return count;
    }
  }
  return null;
}

int _assignTracks(List<_Rail> rails, int start, int end) {
  if (end - start < 2) return end - start;
  final lanes = <List<_Rail>>[];
  for (var i = start; i < end; i++) {
    final rail = rails[i];
    final lane = lanes.indexWhere(
      (items) => items.last.right + _clearance < rail.left,
    );
    if (lane == -1) {
      lanes.add([rail]);
    } else {
      lanes[lane].add(rail);
    }
  }
  // Swapping adjacent lanes changes only crossings between that pair.
  for (var pass = 0; pass < math.min(lanes.length, 6); pass++) {
    var improved = false;
    for (var i = 1; i < lanes.length; i++) {
      final a = lanes[i - 1], b = lanes[i];
      final before =
          _stemsCrossing(a, b, parents: false) +
          _stemsCrossing(b, a, parents: true);
      final after =
          _stemsCrossing(b, a, parents: false) +
          _stemsCrossing(a, b, parents: true);
      if (after < before) {
        lanes[i - 1] = b;
        lanes[i] = a;
        improved = true;
      }
    }
    if (!improved) break;
  }

  if (end - start <= 32 && lanes.length >= 2) {
    final count = _orderRails(lanes, rails.getRange(start, end));
    if (count != null) return count;
  }
  for (final (i, lane) in lanes.indexed) {
    for (final rail in lane) {
      rail.track = i - (lanes.length - 1) / 2;
    }
  }
  return lanes.length;
}

Map<String, int> _generationRanks(
  Iterable<String> ids,
  Map<String, Set<String>> children,
) {
  final incoming = {for (final id in ids) id: 0};
  for (final group in children.values) {
    for (final child in group) {
      incoming[child] = incoming[child]! + 1;
    }
  }
  final queue = Queue.of(ids.where((id) => incoming[id] == 0));
  final ranks = <String, int>{}, pending = <String, int>{};
  while (queue.isNotEmpty) {
    final id = queue.removeFirst(), rank = pending[id] ?? 0;
    ranks[id] = rank;
    for (final child in children[id] ?? const <String>{}) {
      pending[child] = math.max(pending[child] ?? 0, rank + 1);
      incoming[child] = incoming[child]! - 1;
      if (incoming[child] == 0) queue.add(child);
    }
  }
  return ranks;
}

Map<String, String> _siblingGroups(
  List<List<String>> rows,
  Map<String, List<String>> members,
  Map<String, Set<String>> parentsOf,
) {
  final cohort = <String, String>{};

  // Keep siblings and their partners in a contiguous run. Connect
  // through a representative per parent and row, even for half siblings.
  for (final row in rows) {
    final first = <String, String>{};
    final neighbours = <String, List<String>>{};
    for (final g in row) {
      for (final id in members[g]!) {
        for (final p in parentsOf[id] ?? const <String>{}) {
          final other = first.putIfAbsent(p, () => g);
          if (other == g) continue;
          (neighbours[g] ??= []).add(other);
          (neighbours[other] ??= []).add(g);
        }
      }
    }
    for (final g in neighbours.keys) {
      if (cohort.containsKey(g)) continue;
      final todo = [g];
      while (todo.isNotEmpty) {
        final h = todo.removeLast();
        if (cohort.containsKey(h)) continue;
        cohort[h] = g;
        todo.addAll(neighbours[h]!);
      }
    }
  }
  return cohort;
}

// Start each branch near the middle of the space occupied by its households.
// The component traversal gives us a spanning tree even with shared ancestors.
// Count it from the leaves upwards, then assign consecutive intervals without
// recursion (a long single line of descent must not exhaust the stack).
Map<String, int> _branchCenters(
  List<String> sheet,
  Map<String, List<String>> branches,
  Map<String, Set<String>> down,
) {
  final span = <String, int>{}, forks = <String>{};
  final upstream = <String>{}, downstream = <String>{};
  for (final g in sheet.reversed) {
    final next = branches[g] ?? const <String>[];
    span[g] = next.fold(1, (n, h) => n + span[h]!);
    if (next.length > 1 || next.any(forks.contains)) forks.add(g);
    for (final h in next) {
      if (down[g]!.contains(h)) {
        downstream.add(g);
      } else {
        upstream.add(g);
      }
      if (upstream.contains(h)) upstream.add(g);
      if (downstream.contains(h)) downstream.add(g);
    }
  }
  // Extending a single line does not make it wider. Keep such lines in
  // family order even when one has more generations than the other.
  int weight(String g) => forks.contains(g) ? span[g]! : 0;
  final start = <String, int>{}, center = <String, int>{};
  for (final (i, g) in sheet.indexed) {
    final left = start[g] ?? i;
    center[g] = 2 * left + span[g]!;
    final next = branches[g];
    if (next == null) continue;
    // Preserve family order on a pure line of ancestry or descent. Only
    // mixed branches need to make space on both sides for in-laws.
    if (next.length > 1 && upstream.contains(g) && downstream.contains(g)) {
      final ordinal = {for (final (j, h) in next.indexed) h: j};
      next.sort((a, b) {
        final children = down[g]!;
        if (children.contains(a) != children.contains(b)) {
          return children.contains(a) ? 1 : -1;
        }
        final cmp = weight(a).compareTo(weight(b));
        return cmp != 0 ? cmp : ordinal[a]!.compareTo(ordinal[b]!);
      });
    }
    var cursor = left + 1;
    for (final h in next) {
      start[h] = cursor;
      cursor += span[h]!;
    }
  }
  return center;
}

class TreePlan {
  final points = <String, Offset>{};
  final familyLines = <FamilyPath>[];
  Size size = const Size(420, 240);

  TreePlan(Atlas atlas, Set<String>? visible) {
    final ids = visible ?? atlas.people.keys.toSet();
    if (ids.isEmpty) return;
    final birthYears = <String, int>{
      if (visible == null)
        for (final p in atlas.people.values) p.id: ?_birthYear(p),
    };
    _layout(atlas, ids, visible == null, birthYears);
  }

  void _layout(
    Atlas atlas,
    Set<String> ids,
    bool whole,
    Map<String, int> birthYears, [
    Map<String, int>? peerRanks,
  ]) {
    final sets = {for (final id in ids) id: id};
    final earliest = {...birthYears}, latest = {...birthYears};
    String group(String id) {
      var root = id;
      while (sets[root] != root) {
        root = sets[root]!;
      }
      while (sets[id] != root) {
        final next = sets[id]!;
        sets[id] = root;
        id = next;
      }
      return root;
    }

    final families = <FamilyPath>[];
    final partners = <String, Set<String>>{};
    for (final (i, f) in atlas.families.indexed) {
      final parents = f.parents.where(ids.contains).toList();
      final children = f.children.keys.where(ids.contains).toList();
      if (parents.length + children.length < 2) continue;
      families.add(FamilyPath(f, i));
      final peers = parents.isEmpty ? children : parents;
      final anchors = <int?, String>{};
      for (final p in peers) {
        final anchor = anchors.putIfAbsent(peerRanks?[p], () => p);
        final a = group(anchor), b = group(p);
        if (a == b) continue;
        final first = [earliest[a], earliest[b]].nonNulls;
        final last = [latest[a], latest[b]].nonNulls;
        if (first.isNotEmpty) {
          final lo = first.reduce(math.min), hi = last.reduce(math.max);
          if (hi - lo > _generationYears) continue;
          earliest[a] = lo;
          latest[a] = hi;
        }
        sets[b] = a;
      }
      if (parents.length == 2 && group(parents.first) == group(parents.last)) {
        (partners[parents.first] ??= {}).add(parents.last);
        (partners[parents.last] ??= {}).add(parents.first);
      }
    }
    final members = <String, List<String>>{};
    for (final id in ids) {
      (members[group(id)] ??= []).add(id);
    }
    final down = {for (final g in members.keys) g: <String>{}};
    final adjacent = {for (final g in members.keys) g: <String>{}};
    final parentsOf = <String, Set<String>>{},
        childrenOf = <String, Set<String>>{};
    final linksAt = <String, List<FamilyPath>>{};
    for (final link in families) {
      final f = link.family;
      final parents = f.parents.where(ids.contains);
      final children = f.children.keys.where(ids.contains);
      final anchor = parents.firstOrNull ?? children.first;
      (linksAt[group(anchor)] ??= []).add(link);
      if (whole || peerRanks != null) {
        for (final peer in parents.isEmpty ? children : parents) {
          final from = group(anchor), to = group(peer);
          if (from != to) {
            adjacent[from]!.add(to);
            adjacent[to]!.add(from);
          }
        }
      }
      for (final p in parents) {
        final from = group(p);
        for (final c in children) {
          final to = group(c);
          (parentsOf[c] ??= {}).add(p);
          (childrenOf[p] ??= {}).add(c);
          if (down[from]!.add(to) && from != to) {
            adjacent[from]!.add(to);
            adjacent[to]!.add(from);
          }
        }
      }
    }
    final level = _generationRanks(members.keys, down);
    if (peerRanks == null && level.length < members.length) {
      // Acyclic ancestry can form a cycle once partners share a row.
      // In the affected households only, split peers by individual generation.
      final individual = _generationRanks(ids, childrenOf);
      _layout(atlas, ids, whole, birthYears, {
        for (final id in ids)
          if (!level.containsKey(group(id))) id: individual[id] ?? 0,
      });
      return;
    }
    final ranked = level.keys.toList();
    for (final g in members.keys) {
      level.putIfAbsent(g, () => 0);
    }
    // Founders with no recorded ancestors can sit immediately above their
    // children, even when the other side of a marriage goes back further.
    for (final g in ranked.reversed) {
      if (down[g]!.isNotEmpty) {
        level[g] = math.max(
          level[g]!,
          down[g]!.map((h) => level[h]!).reduce(math.min) - 1,
        );
      }
    }
    final timeline = whole
        ? _timelineRows(atlas, members, birthYears, adjacent, down, level)
        : const <String, int>{};
    final seen = <String>{}, dated = <String>[], undated = <List<String>>[];
    final branches = <String, List<String>>{};
    final componentOf = <String, int>{};
    for (final start in members.keys) {
      if (!seen.add(start)) continue;
      final component = <String>[];
      final todo = Queue.of([start]);
      while (todo.isNotEmpty) {
        final g = todo.removeLast();
        component.add(g);
        for (final h in adjacent[g]!) {
          if (!seen.add(h)) continue;
          todo.add(h);
          if (whole) (branches[g] ??= []).add(h);
        }
      }
      if (timeline.containsKey(start)) {
        for (final g in component) {
          componentOf[g] = dated.length;
        }
        dated.addAll(component);
      } else {
        undated.add(component);
      }
    }
    double top = 0, left = 0, bandHeight = 0, maxRight = 420, maxBottom = 0;
    double undatedLeft = 0;
    for (final sheet in [if (dated.isNotEmpty) dated, ...undated]) {
      final rows = <List<String>>[], links = <FamilyPath>[];
      for (final g in sheet) {
        final row = timeline[g] ?? level[g]!;
        while (rows.length <= row) {
          rows.add([]);
        }
        rows[row].add(g);
        links.addAll(linksAt[g] ?? const []);
      }
      if (whole) {
        final center = _branchCenters(sheet, branches, down);
        final index = {for (final (i, g) in sheet.indexed) g: i};
        for (final row in rows) {
          row.sort((a, b) {
            final cmp = center[a]!.compareTo(center[b]!);
            return cmp != 0 ? cmp : index[a]!.compareTo(index[b]!);
          });
        }
      }
      final widths = [
        for (final row in rows) row.fold(0, (n, g) => n + members[g]!.length),
      ];
      final seedWidth = widths.reduce(math.max) * xStep;
      final xs = <String, double>{};
      final rowOf = <String, int>{};
      void place(int r) {
        var x = (seedWidth - widths[r] * xStep) / 2 + xStep / 2;
        for (final g in rows[r]) {
          for (final id in members[g]!) {
            xs[id] = x;
            rowOf[id] = r;
            x += xStep;
          }
        }
      }

      for (var r = 0; r < rows.length; r++) {
        place(r);
      }
      final cohort = whole
          ? _siblingGroups(rows, members, parentsOf)
          : const <String, String>{};
      // The parents of both partners can share a row. Keep those two
      // households side by side when neither has other children to follow
      // nor a sibling group of its own to keep together.
      final byChild = <String, String>{};
      if (whole) {
        for (final row in rows) {
          final first = <String, String>{};
          for (final g in row) {
            if (cohort.containsKey(g) || down[g]!.length != 1) continue;
            final child = down[g]!.single;
            final other = first.putIfAbsent(child, () => g);
            if (other == g) continue;
            byChild[g] = byChild[other] = other;
          }
        }
      }
      String block(String g) => cohort[g] ?? byChild[g] ?? g;
      // Move partner blocks together; order each block towards its relatives
      // in the neighbouring generation. Preserve the previous order for ties.
      void order(int r, Map<String, Set<String>> relatives) {
        // Only switch direction if the entire household lacks a connection.
        // Otherwise a spouse with no known parents can move the couple away
        // from the other spouse's parents once they have enough children.
        final fallback = !whole
            ? const <String, Set<String>>{}
            : identical(relatives, parentsOf)
            ? childrenOf
            : parentsOf;
        final scores = <String, double>{}, blockScores = <String, double>{};
        for (final g in rows[r]) {
          var sum = 0.0, count = 0;
          final links = whole && !members[g]!.any(relatives.containsKey)
              ? fallback
              : relatives;
          for (final id in members[g]!) {
            final ties = links[id] ?? const <String>{};
            final total = ties.fold(0.0, (n, t) => n + xs[t]!);
            scores[id] = ties.isEmpty ? xs[id]! : total / ties.length;
            sum += total;
            count += ties.length;
          }
          if (!whole || members[g]!.length == 2) {
            members[g]!.sort((a, b) {
              final cmp = scores[a]!.compareTo(scores[b]!);
              return cmp != 0 ? cmp : xs[a]!.compareTo(xs[b]!);
            });
          }
          blockScores[g] = count == 0
              ? members[g]!.fold(0.0, (n, id) => n + xs[id]!) /
                    members[g]!.length
              : sum / count;
          // A single line of descent can swing from one side of a crowded
          // row to the other as the sweep changes direction. Retain part of
          // its current position when ranking it. Alignment remains free.
          if (whole && down[g]!.length == 1) {
            final ids = members[g]!;
            final here = (xs[ids.first]! + xs[ids.last]!) / 2;
            blockScores[g] = .6 * blockScores[g]! + .4 * here;
          }
        }
        // A couple can link two sets of siblings. Order those sets by
        // their parents first, then use both generations to break ties.
        final familyCenter = <String, double>{};
        final center = <String, double>{}, count = <String, int>{};
        for (final g in rows[r]) {
          if (cohort.containsKey(g) || byChild.containsKey(g)) {
            final ties = byChild.containsKey(g) ? childrenOf : parentsOf;
            final family = {for (final id in members[g]!) ...?ties[id]};
            familyCenter[g] =
                family.fold(0.0, (v, p) => v + xs[p]!) / family.length;
          }
          final c = block(g);
          center[c] = (center[c] ?? 0) + blockScores[g]!;
          count[c] = (count[c] ?? 0) + 1;
        }
        center.updateAll((c, sum) => sum / count[c]!);
        rows[r].sort((a, b) {
          if (componentOf[a] != componentOf[b]) {
            return componentOf[a]!.compareTo(componentOf[b]!);
          }
          final ca = block(a), cb = block(b);
          if (ca != cb) {
            final cmp = center[ca]!.compareTo(center[cb]!);
            return cmp != 0
                ? cmp
                : xs[members[ca]!.first]!.compareTo(xs[members[cb]!.first]!);
          }
          if (a == b) return 0;
          final byFamily = familyCenter[a]!.compareTo(familyCenter[b]!);
          if (byFamily != 0) return byFamily;
          final cmp = blockScores[a]!.compareTo(blockScores[b]!);
          return cmp != 0
              ? cmp
              : xs[members[a]!.first]!.compareTo(xs[members[b]!.first]!);
        });
        if (!whole) place(r);
      }

      // In the overview the original depth-first traversal already keeps
      // whole branches adjacent. Keep that order as the initial tie-break.
      if (!whole) {
        for (var pass = 0; pass < 3; pass++) {
          for (var r = rows.length - 2; r >= 0; r--) {
            order(r, childrenOf);
          }
          for (var r = 1; r < rows.length; r++) {
            order(r, parentsOf);
          }
        }
      }
      // In a chain of marriages each pair can be neighbours. Start with
      // the leftmost endpoint chosen by the generations on either side.
      for (final row in rows) {
        for (final g in row) {
          final ids = members[g]!;
          if (ids.length < 3) continue;
          if (ids.any((p) => (partners[p]?.length ?? 0) > 2)) {
            if (whole) {
              final hub = ids.reduce(
                (a, b) =>
                    (partners[a]?.length ?? 0) >= (partners[b]?.length ?? 0)
                    ? a
                    : b,
              );
              ids.remove(hub);
              ids.insert(ids.length ~/ 2, hub);
            }
            continue;
          }
          final first = ids.where((p) => partners[p]?.length == 1).firstOrNull;
          if (first == null) continue;
          final chain = <String>[];
          String? next = first, previous;
          while (next != null) {
            chain.add(next);
            final current = next;
            next = partners[current]!.where((p) => p != previous).firstOrNull;
            previous = current;
          }
          if (chain.length == ids.length) members[g] = chain;
        }
      }
      // Give each partner block a preferred centre from its relatives. Pool
      // overlapping neighbours so neither branch pushes the other off-centre.
      // Members of one household stay together even in sparsely occupied rows.
      const siblingStep = cardWidth + 32;
      void align(
        List<String> row,
        Map<String, Set<String>> ties, {
        bool compact = false,
      }) {
        final offsets = <double>[];
        final pools = <({int start, int count, double sum})>[];
        var boundary = 0.0;
        for (final (i, g) in row.indexed) {
          final ids = members[g]!;
          final half = (ids.length - 1) * _partnerStep / 2;
          final origin = boundary + half;
          offsets.add(origin);
          var sum = 0.0, count = 0;
          for (final (j, id) in ids.indexed) {
            for (final other in ties[id] ?? const <String>{}) {
              sum += xs[other]! - (j * _partnerStep - half);
              count++;
            }
          }
          // Keep a sibling near the edge of the neighbouring household.
          // A soft preference lets a wide descendant branch spread out.
          if (compact && cohort.containsKey(g)) {
            const weight = 3;
            if (i > 0 && cohort[row[i - 1]] == cohort[g]) {
              sum +=
                  weight *
                  (xs[members[row[i - 1]]!.last]! + siblingStep + half);
              count += weight;
            }
            if (i + 1 < row.length && cohort[row[i + 1]] == cohort[g]) {
              sum +=
                  weight *
                  (xs[members[row[i + 1]]!.first]! - siblingStep - half);
              count += weight;
            }
          }
          final target = count == 0
              ? (xs[ids.first]! + xs[ids.last]!) / 2
              : sum / count;
          var pool = (start: i, count: 1, sum: target - origin);
          while (pools.isNotEmpty &&
              pools.last.sum / pools.last.count > pool.sum / pool.count) {
            final before = pools.removeLast();
            pool = (
              start: before.start,
              count: before.count + pool.count,
              sum: before.sum + pool.sum,
            );
          }
          pools.add(pool);
          final next = i + 1 < row.length ? row[i + 1] : null;
          final siblings = cohort[g] != null && cohort[g] == cohort[next];
          boundary =
              origin +
              half +
              (siblings ? siblingStep : cardWidth + (whole ? 52 : 92));
        }
        for (final p in pools) {
          for (var i = p.start; i < p.start + p.count; i++) {
            final ids = members[row[i]]!;
            var x =
                offsets[i] +
                p.sum / p.count -
                (ids.length - 1) * _partnerStep / 2;
            for (final id in ids) {
              xs[id] = x;
              x += _partnerStep;
            }
          }
        }
      }

      for (var r = rows.length - 1; r >= 0; r--) {
        align(rows[r], childrenOf);
      }
      for (var r = 1; r < rows.length; r++) {
        align(rows[r], parentsOf);
      }
      if (whole) {
        final relatives = <String, Set<String>>{
          for (final id in xs.keys) id: {...?parentsOf[id], ...?childrenOf[id]},
        };
        // Sweep in both directions, then let parents and children vote
        // together. Ending on parents alone pulls a newly extended ancestral
        // line away from its children. Finish with spacing only.
        final large = sheet.length > 1000;
        final directional = large ? 1 : 4;
        final reorderPasses = directional + (large ? 1 : 2);
        for (var pass = 0; pass < reorderPasses + (large ? 1 : 2); pass++) {
          for (var r = rows.length - 1; r >= 0; r--) {
            if (pass < reorderPasses) {
              order(r, pass < directional ? childrenOf : relatives);
            }
            align(rows[r], relatives, compact: true);
          }
          for (var r = 0; r < rows.length; r++) {
            if (pass < reorderPasses) {
              order(r, pass < directional ? parentsOf : relatives);
            }
            align(rows[r], relatives, compact: true);
          }
        }
      }
      final xMin = xs.values.reduce(math.min) - cardWidth / 2;
      final width = xs.values.reduce(math.max) + cardWidth / 2 - xMin + 72;
      if (left > undatedLeft && left + width - undatedLeft > 2800) {
        top += bandHeight + 76;
        left = undatedLeft;
        bandHeight = 0;
      }
      xs.updateAll((id, x) => left + 36 + x - xMin);
      final routed = _route(
        links,
        xs,
        rowOf,
        rows.length,
        left + width,
        top,
        left: left,
      );
      left += width + routed.width + 40;
      maxRight = math.max(maxRight, left);
      bandHeight = math.max(bandHeight, routed.height);
      maxBottom = math.max(maxBottom, top + bandHeight);
      if (identical(sheet, dated)) {
        undatedLeft = left;
        bandHeight = 0;
      }
    }
    size = Size(maxRight, maxBottom);
  }

  Size _route(
    List<FamilyPath> links,
    Map<String, double> xs,
    Map<String, int> rowOf,
    int rows,
    double right,
    double top, {
    required double left,
  }) {
    final above = <String, List<FamilyPath>>{},
        below = <String, List<FamilyPath>>{};
    final middle = <FamilyPath, double>{};
    for (final link in links) {
      final f = link.family;
      final ids = [...f.parents, ...f.children.keys].where(xs.containsKey);
      middle[link] = ids.fold(0.0, (n, id) => n + xs[id]!) / ids.length;
      for (final p in f.parents.where(xs.containsKey)) {
        (below[p] ??= []).add(link);
      }
      for (final c in f.children.keys.where(xs.containsKey)) {
        (above[c] ??= []).add(link);
      }
    }
    final pins = <FamilyPath, List<_Pin>>{};
    // Ports on opposite cards can line up. Keep straight connections within
    // a family, but give unrelated stems their own space in the same gap.
    final stems = <(int, int), List<(double, FamilyPath)>>{};
    int bucket(double x) => (x / _clearance).floor();
    double? obstruction(int gap, double x, FamilyPath link) {
      final column = bucket(x);
      for (var i = column - 1; i <= column + 1; i++) {
        final ports = stems[(gap, i)];
        if (ports == null) continue;
        for (final (otherX, other) in ports) {
          if (other != link && (otherX - x).abs() < _clearance - .001) {
            return otherX;
          }
        }
      }
      return null;
    }

    void attach(Map<String, List<FamilyPath>> ports, bool parent) {
      for (final entry in ports.entries) {
        final id = entry.key, routes = entry.value;
        routes.sort((a, b) {
          final cmp = middle[a]!.compareTo(middle[b]!);
          return cmp != 0 ? cmp : a.index.compareTo(b.index);
        });
        final step = math.min(2 * _clearance, (cardWidth - 28) / routes.length);
        final row = rowOf[id]!;
        var previous = xs[id]! - cardWidth / 2;
        for (final (i, link) in routes.indexed) {
          var x = xs[id]! + (i - (routes.length - 1) / 2) * step;
          final obstacle = parent ? null : obstruction(row, x, link);
          if (obstacle != null) {
            final shift = middle[link]! < x ? -_clearance : _clearance;
            for (final candidate in [obstacle + shift, obstacle - shift]) {
              if (candidate < previous + _clearance ||
                  (candidate - xs[id]!).abs() > cardWidth / 2 - 12 ||
                  (i + 1 < routes.length &&
                      candidate + _clearance > x + step) ||
                  obstruction(row, candidate, link) != null) {
                continue;
              }
              x = candidate;
              break;
            }
          }
          previous = x;
          final pin = _Pin(x, row, parent, link.family.children[id] ?? '');
          (pins[link] ??= []).add(pin);
          (stems[(pin.gap, bucket(x))] ??= []).add((x, link));
        }
      }
    }

    attach(below, true);
    attach(above, false);
    final gaps = List.generate(rows + 1, (_) => <_Rail>[]);
    final detours = <List<_Rail>>[];
    final centers = List.generate(rows, (_) => <double>[]);
    final blocked = List.generate(rows + 1, (_) => <int>{});
    const pitch = _clearance;
    for (final e in xs.entries) {
      centers[rowOf[e.key]!].add(e.value);
    }
    for (final row in centers) {
      row.sort();
    }
    // Let a trunk line up with its own stems, never with another family's.
    final first = ((left + pitch) / pitch).ceil();
    final last = ((right - pitch) / pitch).floor();
    bool clearsCards(int row, int lane, FamilyPath link) {
      final x = lane * pitch;
      return lane >= first &&
          lane <= last &&
          _rowClearsColumn(centers[row], x) &&
          obstruction(row, x, link) == null &&
          obstruction(row + 1, x, link) == null;
    }

    var outside = 0;
    List<double> detour(FamilyPath link, int start, int end) {
      // Balance the two ends of the connection even if several siblings
      // share a single parent. Keep a long link close to both generations.
      double mean(bool parent) {
        var sum = 0.0, count = 0;
        for (final pin in pins[link]!) {
          if (pin.parent != parent) continue;
          sum += pin.x;
          count++;
        }
        return count == 0 ? middle[link]! : sum / count;
      }

      final center = ((mean(true) + mean(false)) / (2 * pitch)).round();
      bool clear(int row, int lane) =>
          !blocked[row].contains(lane) &&
          !blocked[row + 1].contains(lane) &&
          clearsCards(row, lane, link);

      // Prefer a single straight run. When rows are staggered, change
      // columns in a gap instead of going around the entire tree.
      int? nearest(int from, int to, int radius) {
        for (var i = 0; i <= 2 * radius; i++) {
          final lane = center + (i.isEven ? i ~/ 2 : -(i + 1) ~/ 2);
          if (lane < first || lane > last) continue;
          var row = from;
          while (row < to && clear(row, lane)) {
            row++;
          }
          if (row == to) return lane;
        }
        return null;
      }

      final straight = nearest(start, end, 20);
      final lanes = <int?>[];
      for (var row = start; row < end; row++) {
        final previous = lanes.lastOrNull;
        lanes.add(
          straight ??
              (previous != null && clear(row, previous)
                  ? previous
                  : nearest(row, row + 1, last - first)),
        );
      }
      for (final (i, lane) in lanes.indexed) {
        if (lane == null) continue;
        blocked[start + i].add(lane);
        blocked[start + i + 1].add(lane);
      }
      double? overflow;
      return [
        for (final lane in lanes)
          lane == null
              ? (overflow ??= right + outside++ * pitch)
              : lane * pitch,
      ];
    }

    for (final link in links) {
      final byGap = <int, List<_Pin>>{};
      for (final pin in pins[link]!) {
        (byGap[pin.gap] ??= []).add(pin);
      }
      final start = byGap.keys.reduce(math.min),
          end = byGap.keys.reduce(math.max);
      final trunks = start == end ? const <double>[] : detour(link, start, end);
      final rails = <_Rail>[];
      for (var gap = start; gap <= end; gap++) {
        final incoming = gap == start ? null : trunks[gap - start - 1];
        final outgoing = gap == end ? null : trunks[gap - start];
        // Only short runs need placeholders to compare alternate columns.
        if (end - start > _maxRefineRows &&
            incoming == outgoing &&
            !byGap.containsKey(gap)) {
          continue;
        }
        final rail = _Rail(link, byGap[gap] ?? const [], incoming, outgoing);
        gaps[gap].add(rail);
        rails.add(rail);
      }
      if (trunks.isNotEmpty) detours.add(rails);
    }

    for (final rails in detours) {
      _refineDetour(rails, gaps, blocked, clearsCards, right);
      rails.removeWhere((rail) => rail.through);
    }

    final neighbours = <FamilyPath, List<(FamilyPath, int)>>{};
    final rowTops = <double>[];
    var y = top;
    for (final (gap, all) in gaps.indexed) {
      all.sort((a, b) {
        final cmp = a.left.compareTo(b.left);
        return cmp != 0 ? cmp : a.link.index.compareTo(b.link.index);
      });
      final horizontal = all.where((rail) => !rail.through).toList();
      gaps[gap] = horizontal;
      // Separate stretches can have opposite optimal lane orders. A busy
      // household should not push unrelated links away from the midline.
      var tracks = 0, start = 0;
      while (start < horizontal.length) {
        var end = start + 1;
        var edge = horizontal[start].right;
        while (end < horizontal.length &&
            horizontal[end].left <= edge + _clearance) {
          edge = math.max(edge, horizontal[end++].right);
        }
        tracks = math.max(tracks, _assignTracks(horizontal, start, end));
        start = end;
      }
      // A family keeps a single ink across rows. Prefer different inks at
      // crossings, then along parallel runs. Limit comparisons in huge fans.
      for (final (i, a) in all.indexed) {
        for (var j = i + 1; j < all.length && j <= i + 32; j++) {
          final b = all[j];
          if (b.left > a.right + 2 * _clearance) break;
          final crosses = a.track < b.track
              ? a.crossingsAbove(b)
              : b.crossingsAbove(a);
          final weight = crosses > 0 ? 100 : 1;
          (neighbours[a.link] ??= []).add((b.link, weight));
          (neighbours[b.link] ??= []).add((a.link, weight));
        }
      }
      final inner = gap > 0 && gap < rows;
      final height = math.max(
        inner ? yStep - cardHeight : 26.0,
        36.0 + math.max(0, tracks - 1) * 17,
      );
      for (final rail in horizontal) {
        rail.y = y + height / 2 + rail.track * 17;
      }
      y += height;
      if (gap < rows) {
        rowTops.add(y);
        y += cardHeight;
      }
    }
    for (final entry in neighbours.entries) {
      final link = entry.key;
      final penalty = List.filled(treeLinkColors.length, 0);
      for (final (other, weight) in entry.value) {
        penalty[other.colorIndex] += weight;
      }
      for (var i = 0; i < penalty.length; i++) {
        if (penalty[i] < penalty[link.colorIndex]) link._ink = i;
      }
    }
    for (final e in xs.entries) {
      points[e.key] = Offset(e.value - cardWidth / 2, rowTops[rowOf[e.key]!]);
    }
    for (final rails in gaps) {
      for (final r in rails) {
        final link = r.link;
        link.line(Offset(r.left, r.y), Offset(r.right, r.y));
        for (final p in r.pins) {
          final edge = rowTops[p.row] + (p.parent ? cardHeight : 0);
          if (p.kind == 'adopted' || p.kind == 'foster') {
            for (double n = r.y; n < edge; n += 7) {
              link.line(Offset(p.x, n), Offset(p.x, math.min(n + 4, edge)));
            }
          } else {
            link.line(Offset(p.x, r.y), Offset(p.x, edge));
          }
          if (r.left < p.x && p.x < r.right) link.joints.add(Offset(p.x, r.y));
        }
        if (r.incoming != null || r.outgoing != null) {
          for (final x in {?r.incoming, ?r.outgoing}) {
            if ((r.left < x && x < r.right) ||
                (r.incoming == r.outgoing && r.left != r.right)) {
              link.joints.add(Offset(x, r.y));
            }
          }
        }
      }
    }
    for (final rails in detours) {
      for (var i = 1; i < rails.length; i++) {
        final x = rails[i].incoming!;
        rails[i].link.line(Offset(x, rails[i - 1].y), Offset(x, rails[i].y));
      }
    }
    familyLines.addAll(links);
    return Size(outside * pitch, y - top);
  }
}
