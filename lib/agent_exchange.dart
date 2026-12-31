import 'dart:convert';

import 'model.dart';
import 'person_relationships.dart';

const agentEventTypes = {
  'BIRT',
  'DEAT',
  'RESI',
  'BAPM',
  'CHR',
  'BURI',
  'OCCU',
  'EDUC',
  'EMIG',
  'IMMI',
  'EVEN',
};

Json personSummary(Person p) => {
  'id': p.id,
  'name': p.name,
  'maiden': p.maiden,
  'years': p.years,
  'birthPlace': p.birthPlace,
};

Person _person(Atlas atlas, String id) =>
    atlas.people[id] ??
    (throw FormatException('Osoba nenalezena / Unknown person: $id'));

Json agentCard(Atlas atlas, String projectId, String id) {
  final person = _person(atlas, id);
  final relatives = PersonRelationships(atlas, id).selected;
  relatives[RelativeRole.sibling] = atlas.siblingsOf(id);
  final citationIds = {
    for (final e in person.events) ...strings(e['citations']),
  };
  final citations = atlas.citations
      .where((c) => citationIds.contains(c['id']))
      .toList();
  final sourceIds = citations.map((c) => c['source']).toSet();
  final mediaIds = {
    ...person.media,
    for (final c in citations) ...strings(c['media']),
  };
  return {
    'projectId': projectId,
    'projectTitle': atlas.title,
    'revision': atlas.revision,
    'person': person.toJson(),
    'relatives': {
      for (final r in relatives.entries)
        r.key.name: [
          for (final pid in r.value) personSummary(atlas.people[pid]!),
        ],
    },
    'families': [
      for (final f in atlas.families)
        if (f.parents.contains(id) || f.children.containsKey(id)) f.toJson(),
    ],
    'citations': citations,
    'sources': [
      for (final s in atlas.sources)
        if (sourceIds.contains(s['id']) ||
            strings(s['media']).any(mediaIds.contains))
          {
            ...s,
            if (s.containsKey('media'))
              'media': strings(s['media']).where(mediaIds.contains).toList(),
          },
    ],
    'media': [
      for (final m in atlas.media)
        if (mediaIds.contains(m['id'])) m,
    ],
    'proposalTemplate': {
      'projectId': projectId,
      'personId': id,
      'revision': atlas.revision,
      'event': {'type': 'RESI', 'date': '', 'place': ''},
      'citation': {
        'source': {'title': ''},
        'page': '',
      },
    },
  };
}

Json _object(dynamic value, Set<String> keys, String name) {
  if (value is! Json) {
    throw FormatException('Očekáván objekt / Expected object: $name');
  }
  for (final key in value.keys) {
    if (!keys.contains(key)) {
      throw FormatException('Neznámé pole / Unknown field: $name.$key');
    }
  }
  return value;
}

String _text(Json object, String key, {bool required = false}) {
  final value = object[key] ?? '';
  if (value is! String || (required && value.trim().isEmpty)) {
    throw FormatException('Neplatný text / Invalid text: $key');
  }
  return value.trim();
}

// Imported identifiers can differ only by whitespace. Never redirect a
// proposal to a different person, event or record by normalizing its ID.
String _id(Json object, [String key = 'id']) {
  final value = object[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Neplatné ID / Invalid ID: $key');
  }
  return value;
}

Json parseProposal(String input) => _proposal(jsonDecode(input));

Json _proposal(Object? input) => _object(input, {
  'projectId',
  'personId',
  'revision',
  'event',
  'citation',
  'finding',
}, 'proposal');

const maxAgentChanges = 25;

class StaleProposal extends FormatException {
  const StaleProposal()
    : super(
        'Karta se změnila. Načtěte ji znovu / Stale revision. Read the card again',
      );
}

class InvalidAgentChange extends FormatException {
  InvalidAgentChange(this.index, String reason)
    : super('changes[$index]: $reason');
  final int index;
}

/// CLI only. Keep the profile's clipboard limited to the selected person.
Json prepareAgentChanges(Atlas atlas, String projectId, Json input) {
  if (!input.containsKey('changes')) {
    return prepareProposal(atlas, projectId, _proposal(input));
  }
  _object(input, {'projectId', 'revision', 'changes'}, 'batch');
  final changes = input['changes'];
  if (changes is! List || changes.isEmpty || changes.length > maxAgentChanges) {
    throw const FormatException('Expected 1..$maxAgentChanges changes');
  }
  final results = <Json>[];
  for (final (index, change) in changes.indexed) {
    try {
      final item = _object(change, {
        'personId',
        'event',
        'citation',
        'finding',
      }, 'change');
      results.add(
        prepareProposal(atlas, projectId, {
          'projectId': input['projectId'],
          'revision': input['revision'],
          ...item,
        }),
      );
    } on StaleProposal {
      rethrow;
    } on FormatException catch (error) {
      throw InvalidAgentChange(index, error.message);
    }
  }
  return {'projectId': projectId, 'changes': results};
}

Json _record(List<Json> entries, String id, String kind) {
  final matches = entries.where((e) => e['id'] == id);
  if (matches.length != 1) {
    throw FormatException(
      'Nejednoznačné nebo neznámé ID / Ambiguous or unknown $kind: $id',
    );
  }
  return matches.single;
}

Json _source(Atlas atlas, dynamic input) {
  final s = _object(input, {'id', 'title', 'archive', 'ref'}, 'source');
  if (s.containsKey('id')) {
    _object(s, {'id'}, 'source');
    return _record(atlas.sources, _id(s), 'source');
  }
  final fields = {
    'title': _text(s, 'title', required: true),
    'archive': _text(s, 'archive'),
    'ref': _text(s, 'ref'),
  };
  final matches = atlas.sources.where(
    (s) => fields.entries.every((e) => (s[e.key] ?? '') == e.value),
  );
  if (matches.length > 1) {
    throw const FormatException(
      'Více shodných pramenů, použijte ID / Ambiguous source, use ID',
    );
  }
  if (matches.isNotEmpty) return matches.first;
  final result = {'id': newId(), ...fields};
  atlas.sources.add(result);
  return result;
}

Json _citation(Atlas atlas, dynamic input) {
  final c = _object(input, {
    'id',
    'source',
    'page',
    'url',
    'text',
    'note',
  }, 'citation');
  if (c.containsKey('id')) {
    _object(c, {'id'}, 'citation');
    return _record(atlas.citations, _id(c), 'citation');
  }
  final fields = {
    for (final k in ['page', 'url', 'text', 'note']) k: _text(c, k),
  };
  if (fields.values.every((v) => v.isEmpty)) {
    throw const FormatException(
      'Doplňte stranu, odkaz, přepis nebo poznámku / Include a citation locator or text',
    );
  }
  final source = _source(atlas, c['source']);
  final matches = atlas.citations.where(
    (record) =>
        record['source'] == source['id'] &&
        fields.entries.every((e) => (record[e.key] ?? '') == e.value),
  );
  if (matches.length > 1) {
    throw const FormatException(
      'Více shodných citací, použijte ID / Ambiguous citation, use ID',
    );
  }
  if (matches.isNotEmpty) return matches.first;
  final result = {
    'id': newId(),
    'source': source['id'],
    ...fields,
    'media': <String>[],
  };
  atlas.citations.add(result);
  return result;
}

// Parse only unambiguous forms. Free text and ranges need human review.
({String year, int month, int? day})? calendarDateParts(String next) {
  const months = [
    'JAN',
    'FEB',
    'MAR',
    'APR',
    'MAY',
    'JUN',
    'JUL',
    'AUG',
    'SEP',
    'OCT',
    'NOV',
    'DEC',
  ];
  final ged = RegExp(r'^(?:(\d{1,2}) )?([A-Z]{3}) (\d{4})$')
      .firstMatch(next.toUpperCase());
  final iso = RegExp(r'^(\d{4})-(\d{2})(?:-(\d{2}))?$').firstMatch(next);
  final cz = RegExp(r'^(\d{1,2})\.\s*(\d{1,2})\.\s*(\d{4})$').firstMatch(next);
  final (String? year, int month, int? day) = switch ((ged, iso, cz)) {
    (final g?, _, _) => (
      g[3],
      months.indexOf(g[2]!) + 1,
      int.tryParse(g[1] ?? ''),
    ),
    (_, final i?, _) => (i[1], int.parse(i[2]!), int.tryParse(i[3] ?? '')),
    (_, _, final c?) => (c[3], int.parse(c[2]!), int.parse(c[1]!)),
    _ => (null, 0, 0),
  };
  if (year == null || month < 1 || month > 12) return null;
  final date = DateTime.utc(int.parse(year), month, day ?? 1);
  if (date.month != month || date.day != (day ?? 1)) return null;
  return (year: year, month: month, day: day);
}

bool _refinesYear(String old, String next) =>
    RegExp(r'^\d{4}$').hasMatch(old) && calendarDateParts(next)?.year == old;

bool _matchesPhrase(String phrase, String next) {
  if (phrase.isEmpty || phrase == next || _refinesYear(phrase, next)) {
    return true;
  }
  final stated = calendarDateParts(phrase);
  final proposed = calendarDateParts(next);
  return stated != null &&
      proposed != null &&
      stated.year == proposed.year &&
      stated.month == proposed.month &&
      (stated.day == null || stated.day == proposed.day);
}

/// Prepare the edit on a detached project. The caller saves this same copy only
/// after validation and, for clipboard changes, after the user accepts it.
Json prepareProposal(
  Atlas atlas,
  String projectId,
  Json input, {
  String? expectedPerson,
}) {
  final pid = _id(input, 'personId');
  if (input['projectId'] != projectId ||
      (expectedPerson != null && pid != expectedPerson)) {
    throw const FormatException(
      'Návrh patří jiné kartě nebo projektu / Wrong person or project',
    );
  }
  if (input['revision'] is! int) {
    throw const FormatException(
      'Očekáváno celé číslo / Expected integer: revision',
    );
  }
  if (input['revision'] != atlas.revision) {
    throw const StaleProposal();
  }
  final person = _person(atlas, pid);
  final result = <String, dynamic>{
    'projectId': projectId,
    'personId': pid,
    'personName': person.name,
  };
  if (input.containsKey('finding')) {
    _object(input, {
      'projectId',
      'personId',
      'revision',
      'finding',
    }, 'proposal');
    final f = _object(input['finding'], {'title', 'note'}, 'finding');
    final entry = {
      'id': newId(),
      'title': _text(f, 'title', required: true),
      'note': _text(f, 'note', required: true),
      'subject': person.pickerLabel,
      'person': '',
      'status': 'pending',
      'date': DateTime.now().toIso8601String().substring(0, 10),
    };
    atlas.journal.add(entry);
    return {...result, 'finding': entry};
  }
  final e = _object(input['event'], {
    'id',
    'type',
    'date',
    'place',
    'detail',
    'value',
  }, 'event');
  final type = _text(e, 'type', required: true);
  final old = e.containsKey('id')
      ? _record(person.events, _id(e), 'event')
      : null;
  if (old == null &&
      (type == 'BIRT' || type == 'DEAT') &&
      person.events.any((e) => e['type'] == type)) {
    throw const FormatException(
      'Uveďte ID existující události / Specify the existing event ID',
    );
  }
  if (old == null && !agentEventTypes.contains(type) ||
      old != null && (old['type'] != type || isNegatedEvent(old))) {
    throw const FormatException(
      'Neslučitelný druh události / Incompatible event type or negated event',
    );
  }
  final facts = {
    for (final k in ['date', 'place', 'value', 'detail'])
      if (e.containsKey(k) && _text(e, k).isNotEmpty) k: _text(e, k),
  };
  if (isNegatedEvent({'type': type, ...facts})) {
    throw const FormatException(
      'Popření události zapište jako nález k ověření / Use finding for a negated event',
    );
  }
  if (old == null && facts.isEmpty) {
    throw const FormatException(
      'Chybí údaj o události / Missing event details',
    );
  }
  final target = old ?? event(type, '');
  final before = {...target};
  final date = facts['date'];
  final phrase = (target['datePhrase'] as String? ?? '').trim();
  if (date != null && date != target['date'] && !_matchesPhrase(phrase, date)) {
    throw FormatException(
      'Rozpor se slovním zápisem data. Použijte nález k ověření / Conflicting date wording, use finding: $phrase',
    );
  }
  for (final field in facts.entries) {
    final prior = target[field.key] ?? '';
    if (prior != '' &&
        prior != field.value &&
        !(field.key == 'date' && _refinesYear(prior, field.value))) {
      throw FormatException(
        'Rozpor v poli ${field.key}. Použijte nález k ověření / Conflicting value, use finding: $prior',
      );
    }
  }
  final citation = _citation(atlas, input['citation']);
  final refs = strings(target['citations']);
  if (!refs.contains(citation['id'])) refs.add(citation['id']);
  target.addAll({...facts, 'citations': refs});
  if (old == null) person.events.add(target);
  return {
    ...result,
    'before': old == null ? null : before,
    // A later item in the same batch may enrich this event again.
    'event': {...target},
    'citation': citation,
    'source': _record(atlas.sources, citation['source'], 'source'),
  };
}
