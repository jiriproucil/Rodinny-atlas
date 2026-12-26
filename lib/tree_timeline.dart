part of 'tree.dart';

// A row can span roughly one generation. A parent-child link starts a new
// row even when both births fall in that interval.
const _generationYears = 28;
final _yearDigits = RegExp(r'(?<!\d)\d{3,4}(?!\d)');
final _clockTime = RegExp(
  r'\d{1,2}:\d{2}(?::\d{2}(?:[.,]\d+)?)?(?:\s*[+-](?:0\d|1[0-4]):?[0-5]\d(?!\d))?',
);

int? _dateYear(String? date, String? phrase) {
  for (final text in [date, phrase].nonNulls) {
    // Neither fractional seconds nor UTC offsets are a second year.
    final value = text.contains(':') ? text.replaceAll(_clockTime, ' ') : text;
    final years = _yearDigits.allMatches(value).take(2).iterator;
    if (!years.moveNext()) continue;
    final first = int.parse(years.current.group(0)!);
    if (!years.moveNext()) return first;
    return (first + int.parse(years.current.group(0)!)) ~/ 2;
  }
  return null;
}

int? _birthYear(Person person) {
  int? baptism;
  for (final e in person.events) {
    if (isNegatedEvent(e)) continue;
    switch (e['type']) {
      case 'BIRT':
        final year = _dateYear(e['date'], e['datePhrase']);
        if (year != null) return year;
      case 'CHR':
      case 'BAPM':
        baptism ??= _dateYear(e['date'], e['datePhrase']);
    }
  }
  return baptism;
}

int _medianYear(List<int> years) {
  years.sort();
  return (years[(years.length - 1) ~/ 2] + years[years.length ~/ 2]) ~/ 2;
}

// A crowded generation can occupy several screen widths. Use a more
// detailed time scale there, including its parents and children. Count
// cards, not households, with a sliding window over the sorted years.
Queue<int> _busyYears(
  List<String> groups,
  Map<String, int> years,
  Map<String, List<String>> members,
) {
  const crowded = 24;
  final busy = Queue<int>();
  var start = 0, count = 0;
  for (final g in groups) {
    final year = years[g]!;
    count += members[g]!.length;
    while (year - years[groups[start]]! >= _generationYears) {
      count -= members[groups[start++]]!.length;
    }
    if (count >= crowded && busy.lastOrNull != year) busy.add(year);
  }
  return busy;
}

Map<String, int> _timelineRows(
  Atlas atlas,
  Map<String, List<String>> members,
  Map<String, int> birthYears,
  Map<String, Set<String>> adjacent,
  Map<String, Set<String>> down,
  Map<String, int> generations,
) {
  final years = <String, int>{}, fallback = <String, int>{};
  final marriages = <String, List<int>>{};
  for (final f in atlas.families) {
    final year = _dateYear(f.date, f.datePhrase);
    if (year == null) continue;
    for (final p in f.parents) {
      (marriages[p] ??= []).add(year - _generationYears);
    }
  }
  for (final entry in members.entries) {
    final births = <int>[], unions = <int>[], deaths = <int>[];
    for (final id in entry.value) {
      if (birthYears[id] case final year?) births.add(year);
      unions.addAll(marriages[id] ?? const []);
      for (final e in atlas.people[id]!.events.where(Person.recordsDeath)) {
        if (_dateYear(e['date'], e['datePhrase']) case final year?) {
          deaths.add(year - 65);
        }
      }
    }
    if (births.isNotEmpty) {
      years[entry.key] = _medianYear(births);
    } else if (unions.isNotEmpty || deaths.isNotEmpty) {
      fallback[entry.key] = _medianYear(unions.isNotEmpty ? unions : deaths);
    }
  }
  if (years.isEmpty && fallback.isEmpty) return {};

  // Use the nearest dated relatives. Collect a complete wave before choosing
  // a year so that equally close relatives contribute regardless of file order.
  Map<String, int> inferNeighbours(Iterable<String> frontier) {
    final hints = <String, List<int>>{};
    for (final g in frontier) {
      for (final other in adjacent[g]!) {
        if (years.containsKey(other)) continue;
        var estimate = years[g]!;
        if (down[g]!.contains(other)) estimate += _generationYears;
        if (down[other]!.contains(g)) estimate -= _generationYears;
        (hints[other] ??= []).add(estimate);
      }
    }
    return hints.map((g, values) => MapEntry(g, _medianYear(values)));
  }

  final births = Map.of(years);
  var wave = inferNeighbours(years.keys);
  for (final e in fallback.entries) {
    wave.putIfAbsent(e.key, () => e.value);
  }
  while (wave.isNotEmpty) {
    years.addAll(wave);
    wave = inferNeighbours(wave.keys);
  }

  // An estimate must not move a documented descendant to a later period.
  final groups = generations.keys.where(years.containsKey).toList();
  final latest = Map.of(births);
  for (final g in groups.reversed) {
    for (final child in down[g]!) {
      if (latest[child] case final upper?) {
        latest[g] = math.min(latest[g] ?? upper, upper);
      }
    }
    if (!births.containsKey(g) && latest.containsKey(g)) {
      years[g] = math.min(years[g]!, latest[g]!);
    }
  }
  for (final g in groups) {
    for (final child in down[g]!) {
      years[child] = math.max(years[child]!, years[g]!);
    }
  }
  final order = {for (final (i, g) in groups.indexed) g: i};
  groups.sort((a, b) {
    final cmp = years[a]!.compareTo(years[b]!);
    return cmp != 0 ? cmp : order[a]!.compareTo(order[b]!);
  });
  final busy = _busyYears(groups, years, members);
  final rows = <String, int>{}, afterParent = <String, int>{};
  var row = 0, startYear = years[groups.first]!;
  for (final g in groups) {
    // Busy years are the right endpoints of one-generation windows.
    while (busy.isNotEmpty && busy.first < startYear - _generationYears) {
      busy.removeFirst();
    }
    final dense =
        busy.isNotEmpty && busy.first < startYear + 2 * _generationYears;
    // Narrow bands fit roughly three rows per crowded generation.
    final span = dense ? 11 : _generationYears;
    final gap = years[g]! - startYear;
    final minimum = afterParent[g] ?? 0;
    if (gap >= span || (!dense && minimum > row)) {
      // Keep gaps across centuries visible without acres of empty canvas.
      row += (gap ~/ _generationYears).clamp(1, 4);
      startYear = years[g]!;
    }
    // In a dense period a short generation only shifts its own descendants.
    // Restarting the calendar band would also move unrelated families.
    final target = math.max(row, minimum);
    rows[g] = target;
    for (final child in down[g]!) {
      afterParent[child] = math.max(afterParent[child] ?? 0, target + 1);
    }
  }
  // A calendar boundary can split siblings born just a few years apart.
  // Move their households together only within one generation and only if
  // every parent remains strictly above every child on both sides.
  final up = <String, Set<String>>{};
  for (final g in groups) {
    for (final child in down[g]!) {
      (up[child] ??= {}).add(g);
    }
  }
  final household = {
    for (final g in groups)
      for (final id in members[g]!) id: g,
  };
  for (final family in atlas.families) {
    final siblings = family.children.keys
        .map((id) => household[id])
        .nonNulls
        .toSet();
    if (siblings.length < 2) continue;
    final levels = [for (final g in siblings) rows[g]!]..sort();
    // In a dense period a single generation can now span two row breaks.
    if (levels.last == levels.first || levels.last - levels.first > 2) continue;
    final dates = [
      for (final g in siblings) years[g]!,
      for (final id in family.children.keys) ?birthYears[id],
    ];
    if (dates.reduce(math.max) - dates.reduce(math.min) >= _generationYears) {
      continue;
    }
    final preferred = levels[(levels.length - 1) ~/ 2];
    for (final target in {preferred, levels.first, levels.last}) {
      if (siblings.any(
        (g) =>
            (up[g] ?? const <String>{}).any((p) => rows[p]! >= target) ||
            down[g]!.any((c) => rows[c]! <= target),
      )) {
        continue;
      }
      for (final g in siblings) {
        rows[g] = target;
      }
      break;
    }
  }
  return rows;
}
