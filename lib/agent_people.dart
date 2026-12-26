import 'dart:collection';

import 'agent_exchange.dart';
import 'agent_page.dart';
import 'model.dart';

Json agentOverview(Atlas atlas, String projectId) => {
  'projectId': projectId,
  'projectTitle': atlas.title,
  'revision': atlas.revision,
  'counts': {
    'people': atlas.people.length,
    'families': atlas.families.length,
    'events': atlas.people.values.fold<int>(0, (n, p) => n + p.events.length),
    'sources': atlas.sources.length,
    'citations': atlas.citations.length,
    'findings': atlas.journal.length,
    'media': atlas.media.length,
    'findingFiles': atlas.allFiles.length - atlas.media.length,
  },
};

Iterable<Person> agentMatches(Atlas atlas, String query) {
  final terms = fold(query)
      .split(RegExp(r'[\s,]+'))
      .where((word) => word.isNotEmpty)
      .toSet();
  if (terms.isEmpty) return atlas.people.values;
  return atlas.people.values.where((person) {
    final text = fold('${person.pickerLabel} ${person.birthPlace}');
    return terms.every(text.contains);
  });
}

Json agentSearch(
  Atlas atlas,
  String projectId,
  String query, {
  int limit = 20,
  int offset = 0,
}) => agentPage(
  atlas,
  projectId,
  'people',
  agentMatches(atlas, query),
  personSummary,
  limit: limit,
  offset: offset,
);

void _checkPerson(Atlas atlas, String id) {
  if (!atlas.people.containsKey(id)) {
    throw FormatException('Osoba nenalezena / Unknown person: $id');
  }
}

Map<String, List<Family>> _familiesByMember(Atlas atlas) {
  final index = <String, List<Family>>{};
  for (final family in atlas.families) {
    for (final id in family.parents.followedBy(family.children.keys)) {
      (index[id] ??= []).add(family);
    }
  }
  return index;
}

// The role describes the person being returned, relative to fromId.
Json _link(Family family, String fromId, String toId) {
  final fromParent = family.parents.contains(fromId);
  final toParent = family.parents.contains(toId);
  return {
    'fromId': fromId,
    'familyId': family.id,
    'role': switch ((fromParent, toParent)) {
      (true, true) => 'partner',
      (true, false) => 'child',
      (false, true) => 'parent',
      (false, false) => 'sibling',
    },
    if (fromParent != toParent)
      'kind': family.children[fromParent ? toId : fromId],
  };
}

Json agentRoute(Atlas atlas, String projectId, String fromId, String toId) {
  _checkPerson(atlas, fromId);
  _checkPerson(atlas, toId);
  final path = atlas.route(fromId, toId);
  final families = _familiesByMember(atlas);
  List<Json> links(String from, String to) => [
    for (final f in families[from]!)
      // Mirror Atlas.neighbors: a direct sibling edge requires no named parents.
      if (f.parents.contains(to) ||
          f.children.containsKey(to) &&
              (f.parents.isEmpty || f.parents.contains(from)))
        _link(f, from, to),
  ];

  return {
    'projectId': projectId,
    'projectTitle': atlas.title,
    'revision': atlas.revision,
    'fromId': fromId,
    'toId': toId,
    'connected': path.isNotEmpty,
    'total': path.length,
    'offset': 0,
    'nextOffset': null,
    'people': [
      for (final (i, id) in path.indexed)
        {
          ...personSummary(atlas.people[id]!),
          'links': i == 0 ? <Json>[] : links(path[i - 1], id),
        },
    ],
  };
}

Json agentBranch(
  Atlas atlas,
  String projectId,
  String personId,
  String direction, {
  int depth = 3,
  int limit = 20,
  int offset = 0,
}) {
  _checkPerson(atlas, personId);
  final ancestors = switch (direction) {
    'ancestors' => true,
    'descendants' => false,
    _ => throw const FormatException('Expected ancestors or descendants'),
  };
  if (depth < 1 || depth > 10) {
    throw const FormatException('Expected depth 1..10');
  }

  // Keep each person once, along with all links at their nearest generation.
  final families = _familiesByMember(atlas);
  final generation = {personId: 0};
  final links = <String, List<Json>>{};
  final queue = Queue.of([personId]);
  while (queue.isNotEmpty) {
    final from = queue.removeFirst();
    final level = generation[from]! + 1;
    if (level > depth) break;
    for (final f in families[from] ?? const <Family>[]) {
      if (f.children.containsKey(from) != ancestors) continue;
      for (final id in ancestors ? f.parents : f.children.keys) {
        if (!generation.containsKey(id)) {
          generation[id] = level;
          queue.add(id);
        }
        if (generation[id] == level) {
          (links[id] ??= []).add(_link(f, from, id));
        }
      }
    }
  }
  return {
    ...agentPage(
      atlas,
      projectId,
      'people',
      links.keys,
      (id) => {
        ...personSummary(atlas.people[id]!),
        'generation': generation[id],
        'links': links[id],
      },
      limit: limit,
      offset: offset,
    ),
    'personId': personId,
    'direction': direction,
    'depth': depth,
  };
}
