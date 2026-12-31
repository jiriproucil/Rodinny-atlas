import 'dart:collection';

import 'package:uuid/uuid.dart';

typedef Json = Map<String, dynamic>;
const occurrenceEventTypes = {
  'BIRT',
  'DEAT',
  'BAPM',
  'CHR',
  'BURI',
  'EMIG',
  'IMMI',
};
const appVersion = '2.0.0';
const appAuthor = 'jiriproucil <j.proucil@gmail.com>';

// For descriptive events such as occupation, N can be ordinary text.
bool isNegatedEvent(Json e) =>
    occurrenceEventTypes.contains(e['type']) &&
    e['value'] is String &&
    (e['value'] as String).trim().toUpperCase() == 'N';

String newId() => const Uuid().v4();
String fold(String s) {
  const from = 'áčďéěíňóřšťúůýžäöü';
  const into = 'acdeeinorstuuyzaou';
  // Combining accents also occur in names imported from decomposed Unicode.
  return s.toLowerCase().replaceAll(_combiningAccents, '').split('').map((c) {
    final i = from.indexOf(c);
    return i < 0 ? c : into[i];
  }).join();
}

final _combiningAccents = RegExp(r'[\u0300-\u036f]');

List<T> _items<T>(Object? data) {
  if (data == null) return [];
  if (data is! Iterable) throw const FormatException('Expected a list');
  return [
    for (final item in data)
      if (item is T) item else throw FormatException('Expected a $T item'),
  ];
}

List<String> strings(Object? data) => _items<String>(data);
List<Json> records(Object? data) => _items<Json>(data);

String _readDate(Object? value) {
  if (value == null) return '';
  if (value is String) return value;
  // Some older files contain a year as a JSON integer.
  if (value is int && value > 0 && value <= 9999) return value.toString();
  throw const FormatException('Invalid date');
}

List<Json> _readEvents(Object? rows) {
  if (rows == null) return [];
  if (rows is! List) throw const FormatException('Invalid events');
  return [
    for (final row in rows)
      if (row is Json)
        {...row, 'date': _readDate(row['date']), 'place': row['place'] ?? ''}
      else
        throw const FormatException('Invalid event'),
  ];
}

// x and y describe the fraction of the overflow cropped from the left and
// top. The same framing can therefore be reused at any display resolution.
typedef PortraitCrop = ({double x, double y, double zoom});

class Person {
  Person(
    this.id,
    this.given,
    this.surname, {
    this.maiden = '',
    this.suffix = '',
    this.note = '',
    this.sex = 'U',
    this._portraitId,
    this.portraitCrop,
    List<Json>? events,
    List<String>? media,
  }) : events = events ?? [],
       media = media ?? [];
  final String id;
  String given, surname, maiden, suffix, note, sex;
  final List<Json> events;
  final List<String> media;
  // A portrait is a choice among this person's files, not a second copy.
  String? _portraitId;
  PortraitCrop? portraitCrop;
  String? get portraitId => _portraitId;
  set portraitId(String? value) {
    if (value != _portraitId) portraitCrop = null;
    _portraitId = value;
  }

  Json? get birth => events
      .where((e) => e['type'] == 'BIRT' && !isNegatedEvent(e))
      .firstOrNull;
  Json? get death {
    final deaths = events.where((e) => e['type'] == 'DEAT');
    return deaths.where(recordsDeath).firstOrNull ?? deaths.firstOrNull;
  }

  static bool recordsDeath(Json e) =>
      (e['type'] == 'DEAT' || e['type'] == 'BURI') && !isNegatedEvent(e);
  bool get isDeceased => events.any(recordsDeath);
  String get birthPlace => birth?['place'] ?? '';
  String get name =>
      [given, surname, suffix].where((s) => s.isNotEmpty).join(' ');
  String get pickerLabel =>
      '$name${maiden.isEmpty ? '' : ' ($maiden)'} · $years';
  static final _initial = RegExp(r'^\s*([^\s\p{M}]\p{M}*)', unicode: true);
  String get initials => [
    for (final s in [given, surname]) ?_initial.firstMatch(s)?[1],
  ].join();
  String get years {
    String year(Json? e, String fallback) {
      final date = e == null ? '' : displayDate(e['date'], e['datePhrase']);
      return RegExp(r'\d{4}').firstMatch(date)?.group(0) ??
          (date.isEmpty ? fallback : date);
    }

    final d = death;
    return '${year(birth, '…')} – ${year(d != null && isNegatedEvent(d) ? null : d, isDeceased ? '†' : '…')}';
  }

  Json toJson() => {
    'id': id,
    'given': given,
    'surname': surname,
    'maiden': maiden,
    if (suffix.isNotEmpty) 'suffix': suffix,
    'sex': sex,
    'note': note,
    'events': events,
    'media': media,
    if (portraitId != null) 'portraitId': portraitId,
    if (portraitCrop case final crop?)
      'portraitCrop': {'x': crop.x, 'y': crop.y, 'zoom': crop.zoom},
  };
  factory Person.read(Json j) => Person(
    j['id'],
    j['given'],
    j['surname'],
    maiden: j['maiden'] ?? '',
    suffix: j['suffix'] ?? '',
    note: j['note'] ?? '',
    sex: j['sex'] ?? 'U',
    events: _readEvents(j['events']),
    media: strings(j['media']),
    portraitId: switch (j['portraitId']) {
      null => null,
      String id => id,
      _ => throw const FormatException('Invalid portrait ID'),
    },
    portraitCrop: switch (j['portraitCrop']) {
      null => null,
      {'x': num x, 'y': num y, 'zoom': num zoom} => (
        x: x.toDouble(),
        y: y.toDouble(),
        zoom: zoom.toDouble(),
      ),
      _ => throw const FormatException('Invalid portrait crop'),
    },
  );
}

String displayDate(String date, String? phrase) => [
  date,
  if (phrase != null && phrase != date) phrase,
].where((s) => s.isNotEmpty).join(' · ');

final _yearDigits = RegExp(r'(?<!\d)\d{3,4}(?!\d)');
final _clockTime = RegExp(
  r'\d{1,2}:\d{2}(?::\d{2}(?:[.,]\d+)?)?(?:\s*[+-](?:0\d|1[0-4]):?[0-5]\d(?!\d))?',
);

/// Approximate year for sorting and tree layout. Preserve the recorded text for display.
int? approximateYear(String? date, String? phrase) {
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

class Family {
  Family(
    this.id,
    this.parents, {
    Map<String, String>? children,
    this.date = '',
    this.datePhrase = '',
    this.marriageAffirmed = false,
    this.unnamedParents = false,
    this.separateParentage = false,
  }) : children = children ?? {};
  final String id;
  final List<String> parents;
  final Map<String, String> children;
  String date, datePhrase;
  bool marriageAffirmed;
  final bool unnamedParents;
  // An explicit single-parent family must survive routine reconciliation,
  // even when a partnership with the child's other parent is on file.
  bool separateParentage;
  String get dateLabel => displayDate(date, datePhrase);
  bool get hasMarriage => marriageAffirmed || dateLabel.isNotEmpty;
  bool get siblingGroup => parents.isEmpty && !unnamedParents && !hasMarriage;
  bool conflictsWithKind(String child, String? kind) {
    final recorded = children[child];
    return kind != null &&
        recorded != null &&
        recorded != 'unknown' &&
        kind != 'unknown' &&
        recorded != kind;
  }

  // Completing a marriage would assign this parent to every child in it.
  // Both parents also share a single relationship type per child.
  bool needsSeparateParentLink(String child, String? kind) =>
      hasMarriage && (children.length > 1 || conflictsWithKind(child, kind));

  void removeParent(String id) {
    if (parents.remove(id)) {
      date = '';
      datePhrase = '';
      marriageAffirmed = false;
      separateParentage = parents.length == 1 && children.isNotEmpty;
    }
  }

  bool get emptyLink =>
      !hasMarriage &&
      (parents.isEmpty
          ? children.isEmpty || (siblingGroup && children.length < 2)
          : parents.length == 1 && children.isEmpty);
  Json toJson() => {
    'id': id,
    'parents': parents,
    'children': children,
    'date': date,
    if (datePhrase.isNotEmpty) 'datePhrase': datePhrase,
    if (marriageAffirmed) 'marriageAffirmed': true,
    if (unnamedParents) 'unnamedParents': true,
    if (separateParentage) 'separateParentage': true,
  };
  factory Family.read(Json j) {
    // Interpreting a damaged flag as false can merge independent families
    // or remove an unnamed-parent family on the next save.
    bool flag(String key) {
      final value = j[key];
      if (value == null) return false;
      if (value is! bool) throw FormatException('Invalid family flag: $key');
      return value;
    }

    return Family(
      j['id'],
      strings(j['parents']),
      children: Map<String, String>.from(j['children']),
      date: _readDate(j['date']),
      datePhrase: _readDate(j['datePhrase']),
      marriageAffirmed: flag('marriageAffirmed'),
      unnamedParents: flag('unnamedParents'),
      separateParentage: flag('separateParentage'),
    );
  }
}

enum FamilyLinkIssue {
  cycle,
  overlappingParents,
  conflictingKinds,
  incompatibleRoles,
}

class FamilyLinkConflict implements Exception {
  const FamilyLinkConflict(this.issue, this.child);
  final FamilyLinkIssue issue;
  final String child;
  @override
  String toString() => 'FamilyLinkConflict(${issue.name}: $child)';
}

class UnsupportedProjectVersion extends FormatException {
  const UnsupportedProjectVersion() : super('Unsupported project version');
}

class Atlas {
  Atlas(this.title);
  String title;
  final people = <String, Person>{};
  final families = <Family>[];
  final sources = <Json>[],
      citations = <Json>[],
      journal = <Json>[],
      media = <Json>[];
  int revision = 0;
  // In-memory ownership only. An imported copy receives its own identity.
  Object? projectIdentity;

  // Journal metadata belongs to its entry, never to the shared file picker.
  Iterable<Json> get allFiles sync* {
    yield* media;
    for (final entry in journal) {
      yield* records(entry['files']);
    }
  }

  // Older readers would silently merge explicitly separate families (v3)
  // or discard journal attachments and source links (v2).
  Json toJson() => {
    'version': families.any((f) => f.separateParentage)
        ? 3
        : journal.any((j) => records(j['files']).isNotEmpty) ||
              sources.any((s) => strings(s['media']).isNotEmpty)
        ? 2
        : 1,
    'title': title,
    'people': people.values.map((p) => p.toJson()).toList(),
    'families': families.map((f) => f.toJson()).toList(),
    'sources': sources,
    'citations': citations,
    'journal': journal,
    'media': media,
  };
  factory Atlas.read(Json j) {
    if (!const {1, 2, 3}.contains(j['version'])) {
      throw const UnsupportedProjectVersion();
    }
    final a = Atlas(j['title']);
    // Older imports could store a blank person ID. Assign a repeatable ID
    // so the GUI, CLI and backup reader all see the same family members.
    final oldIds = <String, String>{};
    for (final row in records(j['people'])) {
      final id = row['id'];
      if (id is! String) throw const FormatException('Invalid person ID');
      if (id.trim().isEmpty) {
        oldIds[id] = const Uuid().v5(
          'c5b7cfd4-f823-4aeb-833d-989a250406c1',
          'person/$id',
        );
      }
      final p = Person.read(
        oldIds.containsKey(id) ? {...row, 'id': oldIds[id]} : row,
      );
      if (a.people.containsKey(p.id)) {
        throw const FormatException('Duplicate person ID');
      }
      a.people[p.id] = p;
    }
    for (final (index, row) in records(j['families']).indexed) {
      String legacyId(String part) => const Uuid().v5(
        'c5b7cfd4-f823-4aeb-833d-989a250406c1',
        '$index/$part',
      );
      final familyId = row['id'];
      if (familyId is! String) throw const FormatException('Invalid family ID');
      final f = Family.read(
        familyId.trim().isEmpty ? {...row, 'id': legacyId('family')} : row,
      );
      if (oldIds.isNotEmpty) {
        for (final (index, id) in f.parents.indexed) {
          f.parents[index] = oldIds[id] ?? id;
        }
        for (final e in oldIds.entries) {
          if (!f.children.containsKey(e.key)) continue;
          if (f.children.containsKey(e.value)) {
            throw const FormatException('Duplicate child ID');
          }
          f.children[e.value] = f.children.remove(e.key)!;
        }
      }
      if (f.parents.length <= 2) {
        a.families.add(f);
        continue;
      }
      // Older versions represented all co-parents as partners of one another.
      // Keep those links and each child's recorded parentage during migration.
      if (f.parents.toSet().length != f.parents.length) {
        throw const FormatException('Duplicate parent');
      }
      for (var i = 0; i < f.parents.length - 1; i++) {
        for (var k = i + 1; k < f.parents.length; k++) {
          final primary = i == 0 && k == 1;
          a.families.add(
            Family(primary ? f.id : legacyId('pair/$i/$k'), [
              f.parents[i],
              f.parents[k],
            ], children: primary ? Map.of(f.children) : null),
          );
        }
      }
      if (f.children.isNotEmpty) {
        for (final parent in f.parents.skip(2)) {
          a.families.add(
            Family(legacyId('parent/$parent'), [
              parent,
            ], children: Map.of(f.children)),
          );
        }
      }
      if (f.hasMarriage) {
        a.journal.add({
          'id': legacyId('marriage'),
          'title': f.dateLabel.isEmpty
              ? 'Sňatek bez uvedeného data / Undated marriage'
              : 'Sňatek / Marriage · ${f.dateLabel}',
          'note': f.parents.map((id) => a.people[id]?.name ?? id).join(' · '),
          'date': '',
          'person': '',
          'status': 'pending',
        });
      }
    }
    for (final row in records(j['sources'])) {
      a.sources.add({
        ...row,
        'title': row['title'] ?? row['id'],
        if (row['ref'] is int) 'ref': row['ref'].toString(),
      });
    }
    for (final row in records(j['citations'])) {
      a.citations.add({
        ...row,
        if (row['page'] is int) 'page': row['page'].toString(),
      });
    }
    for (final row in records(j['journal'])) {
      final entry = Json.of(row);
      if (entry['date'] is int) entry['date'] = _readDate(entry['date']);
      final id = entry['person'];
      if (id is String && id.isNotEmpty) {
        _detachJournalSubject(
          entry,
          a.people[oldIds[id] ?? id]?.pickerLabel ?? id,
        );
      }
      a.journal.add(entry);
    }
    for (final row in records(j['media'])) {
      a.media.add({...row, 'name': row['name'] ?? 'attachment'});
    }
    a.validate();
    return a;
  }

  static String _checkLibraryRecord(Json row, List<String> fields) {
    final id = row['id'];
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Missing record ID');
    }
    for (final field in fields) {
      if (row[field] != null && row[field] is! String) {
        throw FormatException('Invalid $field for record $id');
      }
    }
    return id;
  }

  void validate() {
    for (final entry in people.entries) {
      if (entry.key.trim().isEmpty || entry.key != entry.value.id) {
        throw const FormatException('Invalid person ID');
      }
    }
    final keys = <String>{};
    for (final f in families) {
      if (f.id.trim().isEmpty ||
          !keys.add(f.id) ||
          f.parents.length > 2 ||
          f.parents.toSet().length != f.parents.length ||
          ![...f.parents, ...f.children.keys].every(people.containsKey) ||
          f.parents.any(f.children.containsKey)) {
        throw const FormatException('Invalid family');
      }
    }
    final assets = media.map((e) => e['id']).toSet(),
        refs = citations.map((e) => e['id']).toSet(),
        books = sources.map((e) => e['id']).toSet();
    if (assets.length != media.length ||
        refs.length != citations.length ||
        books.length != sources.length) {
      throw const FormatException('Duplicate record');
    }
    for (final source in sources) {
      _checkLibraryRecord(source, const [
        'title',
        'archive',
        'ref',
        'author',
        'abbr',
      ]);
      if (!strings(source['media']).every(assets.contains)) {
        throw const FormatException('Missing source attachment');
      }
    }
    final ids = <String>{};
    for (final file in allFiles) {
      final id = _checkLibraryRecord(file, const ['caption']);
      final hash = file['hash'];
      if (!ids.add(id) ||
          file['name'] is! String ||
          hash is! String ||
          hash.trim().isEmpty) {
        throw FormatException('Invalid attachment: $id');
      }
    }
    final journalIds = <String>{};
    for (final entry in journal) {
      final id = _checkLibraryRecord(entry, const [
        'title',
        'date',
        'status',
        'subject',
        'note',
        'remarks',
      ]);
      if (!journalIds.add(id)) {
        throw FormatException('Duplicate journal entry ID: $id');
      }
    }
    for (final p in people.values) {
      if (!p.media.every(assets.contains)) {
        throw const FormatException('Missing reference');
      }
      if (p.portraitId != null && !p.media.contains(p.portraitId)) {
        throw const FormatException('Portrait must be attached to its owner');
      }
      if (p.portraitCrop case final crop?) {
        if (p.portraitId == null ||
            !(crop.x >= 0 &&
                crop.x <= 1 &&
                crop.y >= 0 &&
                crop.y <= 1 &&
                crop.zoom >= 1 &&
                crop.zoom <= 5)) {
          throw const FormatException('Invalid portrait crop');
        }
      }
      final eventIds = <String>{};
      for (final e in p.events) {
        final id = e['id'], type = e['type'];
        if (id is! String || id.trim().isEmpty || !eventIds.add(id)) {
          throw FormatException('Invalid or duplicate event ID for ${p.id}');
        }
        if (type is! String || type.trim().isEmpty || e['date'] is! String) {
          throw FormatException('Invalid event type or date for $id');
        }
        for (final key in const [
          'place',
          'datePhrase',
          'value',
          'classification',
          'detail',
        ]) {
          if (e[key] != null && e[key] is! String) {
            throw FormatException('Invalid $key for event $id');
          }
        }
        final citations = e['citations'];
        if (citations != null &&
            (citations is! List ||
                !citations.every((c) => c is String && refs.contains(c)))) {
          throw const FormatException('Invalid event citation');
        }
        if (e['occurred'] != null && e['occurred'] is! bool) {
          throw FormatException('Invalid occurrence flag for event $id');
        }
      }
    }
    for (final c in citations) {
      _checkLibraryRecord(c, const ['page', 'url', 'text', 'note']);
      if (!books.contains(c['source']) ||
          !strings(c['media']).every(assets.contains)) {
        throw const FormatException('Missing source or media');
      }
    }
  }

  List<String> search(String value) {
    final find = fold(value.trim());
    return people.values
        .where((p) => fold('${p.name} ${p.maiden}').contains(find))
        .map((p) => p.id)
        .toList();
  }

  Map<String, Set<String>> neighbors() {
    final graph = {for (final id in people.keys) id: <String>{}};
    void edge(String a, String b) {
      graph[a]!.add(b);
      graph[b]!.add(a);
    }

    for (final f in families) {
      if (f.parents.isEmpty) {
        final siblings = f.children.keys.toList();
        for (var i = 0; i < siblings.length; i++) {
          for (var j = i + 1; j < siblings.length; j++) {
            edge(siblings[i], siblings[j]);
          }
        }
      }
      for (var i = 0; i < f.parents.length; i++) {
        final p = f.parents[i];
        for (final q in f.parents.skip(i + 1)) {
          edge(p, q);
        }
        for (final child in f.children.keys) {
          edge(p, child);
        }
      }
    }
    return graph;
  }

  List<String> route(String a, String b) {
    if (!people.containsKey(a) || !people.containsKey(b)) return [];
    if (a == b) return [a];
    // Visit each parentless sibling group just once. Materializing all
    // sibling pairs first would use quadratic space even for a short path.
    final membership = <String, List<Family>>{};
    for (final f in families) {
      for (final id in f.parents.followedBy(f.children.keys)) {
        (membership[id] ??= []).add(f);
      }
    }
    final expanded = <Family>{};
    final via = <String, String?>{a: null}, queue = Queue<String>()..add(a);
    while (queue.isNotEmpty) {
      final id = queue.removeFirst();
      if (id == b) {
        final path = <String>[];
        String? n = b;
        while (n != null) {
          path.add(n);
          n = via[n];
        }
        return path.reversed.toList();
      }
      for (final f in membership[id] ?? const <Family>[]) {
        if (f.parents.isEmpty && !expanded.add(f)) continue;
        final next = f.parents.isEmpty || f.parents.contains(id)
            ? f.parents.followedBy(f.children.keys)
            : f.parents;
        for (final n in next) {
          if (!via.containsKey(n)) {
            via[n] = id;
            queue.add(n);
          }
        }
      }
    }
    return [];
  }

  Set<String> relatives(String id) {
    final result = <String>{id, ...siblingsOf(id)};
    for (final f in families) {
      if (f.parents.contains(id) || f.children.containsKey(id)) {
        result.addAll(f.parents);
        result.addAll(f.children.keys);
      }
    }
    return result;
  }

  Set<String> siblingsOf(String id) {
    final parents = {
      for (final f in families)
        if (f.children.containsKey(id)) ...f.parents,
    };
    return {
      for (final f in families)
        if (f.children.containsKey(id) || f.parents.any(parents.contains))
          ...f.children.keys,
    }..remove(id);
  }

  Iterable<Family> familiesWithParents(Set<String> parents) => families.where(
    (f) => f.parents.length == parents.length && parents.containsAll(f.parents),
  );
  Family? familyWithParents(Set<String> parents) =>
      familiesWithParents(parents).firstOrNull;

  // A dated or confirmed marriage with an unnamed spouse is a specific
  // union. A parent-only edit does not identify that union.
  Family? _implicitFamily(Set<String> parents) {
    if (parents.length != 1) return familyWithParents(parents);
    return familiesWithParents(parents)
        .where((f) => !f.hasMarriage && !f.separateParentage)
        .singleOrNull;
  }

  void reconcileParentLinks() {
    final singlesByChild = <String, List<Family>>{};
    final sharedByChild = <String, List<Family>>{};
    final couplesByParent = <String, List<Family>>{};
    for (final family in families) {
      if (family.parents.isEmpty) continue;
      final byChild = family.parents.length == 1
          ? singlesByChild
          : sharedByChild;
      for (final child in family.children.keys) {
        (byChild[child] ??= []).add(family);
      }
      if (family.parents.length == 2) {
        for (final parent in family.parents) {
          (couplesByParent[parent] ??= []).add(family);
        }
      }
    }

    final emptied = <Family>{};
    for (final entry in singlesByChild.entries) {
      final child = entry.key, singles = entry.value;
      final shared = sharedByChild[child] ?? [];
      if (shared.isEmpty) {
        if (singles.any((f) => f.separateParentage || f.hasMarriage)) continue;
        // Two separate links identify a joint family only if both parents
        // are recorded partners and do not have conflicting relationship types.
        final parents = singles.map((f) => f.parents.single).toSet();
        final kinds = singles.map((f) => f.children[child]!).toSet();
        if (parents.length != 2 || kinds.length != 1) continue;
        final couple = couplesByParent[parents.first]
            ?.where((f) => f.parents.contains(parents.last))
            .singleOrNull;
        if (couple == null) continue;
        couple.children[child] = kinds.single;
        shared.add(couple);
      }
      for (final single in singles) {
        if (single.separateParentage || single.hasMarriage) continue;
        final singleKind = single.children[child];
        if (shared.any(
          (f) =>
              f.parents.contains(single.parents.single) &&
              (f.children[child] == singleKind || singleKind == 'unknown'),
        )) {
          single.children.remove(child);
          if (single.emptyLink) {
            emptied.add(single);
          }
        }
      }
    }
    if (emptied.isNotEmpty) families.removeWhere(emptied.contains);
    pruneRedundantSiblingLinks();
  }

  void pruneRedundantSiblingLinks() {
    final parentsByChild = <String, Set<String>>{};
    for (final f in families) {
      if (f.parents.isEmpty) continue;
      for (final child in f.children.keys) {
        (parentsByChild[child] ??= {}).addAll(f.parents);
      }
    }
    families.removeWhere((f) {
      if (!f.siblingGroup) return false;
      final members = f.children.keys.toList();
      if (members.length < 2) return true;
      // Avoid checking every pair in a large group with a common parent.
      final first = parentsByChild[members.first];
      if (first == null) return false;
      if (first.any(
        (parent) =>
            members.every((id) => parentsByChild[id]?.contains(parent) == true),
      )) {
        return true;
      }
      for (var i = 0; i < members.length; i++) {
        final firstParents = parentsByChild[members[i]];
        if (firstParents == null || firstParents.isEmpty) return false;
        for (var j = i + 1; j < members.length; j++) {
          final secondParents = parentsByChild[members[j]];
          if (secondParents == null ||
              !firstParents.any(secondParents.contains)) {
            return false;
          }
        }
      }
      return true;
    });
  }

  void _checkNewPartnership(Set<String> parents) {
    if (parents.length != 2 || familyWithParents(parents) != null) return;
    final first = parents.first, second = parents.last;
    if (siblingsOf(first).contains(second) ||
        families.any(
          (f) =>
              f.parents.contains(first) && f.children.containsKey(second) ||
              f.parents.contains(second) && f.children.containsKey(first),
        )) {
      throw FamilyLinkConflict(FamilyLinkIssue.incompatibleRoles, second);
    }
  }

  void _checkNewSiblings(Set<String> parents, Set<String> children) {
    if (children.isEmpty) return;
    final siblings = <String>{...children};
    for (final f in families) {
      if (f.parents.any(parents.contains)) siblings.addAll(f.children.keys);
    }
    for (final f in families) {
      if (f.parents.length != 2 || !f.parents.any(children.contains)) continue;
      if (f.parents.every(siblings.contains) &&
          !siblingsOf(f.parents.first).contains(f.parents.last)) {
        throw FamilyLinkConflict(
          FamilyLinkIssue.incompatibleRoles,
          f.parents.firstWhere(children.contains),
        );
      }
    }
  }

  void connectFamily(
    Set<String> parents,
    Set<String> children,
    String kind, {
    String? marriageDate,
    Family? targetFamily,
    bool separateParentage = false,
  }) {
    if (parents.isEmpty ||
        parents.length > 2 ||
        ![...parents, ...children].every(people.containsKey) ||
        parents.intersection(children).isNotEmpty ||
        parents.length == 1 && children.isEmpty) {
      throw ArgumentError('Invalid family members');
    }
    if (targetFamily != null &&
        (!families.contains(targetFamily) ||
            targetFamily.parents.length != parents.length ||
            !parents.containsAll(targetFamily.parents))) {
      throw ArgumentError('The selected family has different parents');
    }
    final existing = targetFamily ?? _implicitFamily(parents);
    _checkNewPartnership(parents);
    _checkNewSiblings(parents, children);
    final additions = <String, String>{};
    final moveFrom = <Family, Set<String>>{};
    final separate = <String, Map<String, String>>{};
    for (final child in children) {
      if (existing?.children.containsKey(child) == true) continue;
      if (parents.any((p) => familyWithParents({p, child}) != null)) {
        throw FamilyLinkConflict(FamilyLinkIssue.incompatibleRoles, child);
      }
      if (parents.any((parent) => wouldCycle(parent, child))) {
        throw FamilyLinkConflict(FamilyLinkIssue.cycle, child);
      }
      final knownKinds = <String, String>{};
      final singleLinks = <Family>[];
      for (final f in families.where(
        (f) => f.children.containsKey(child) && f.parents.any(parents.contains),
      )) {
        // A link in a different union must not be silently moved just
        // because the second spouse was never named. A single-parent
        // selection also cannot decide which existing link to replace.
        if (f.parents.length != 1 || f.hasMarriage || parents.length == 1) {
          throw FamilyLinkConflict(FamilyLinkIssue.overlappingParents, child);
        }
        final parent = f.parents.single, recorded = f.children[child]!;
        if (knownKinds.containsKey(parent) && knownKinds[parent] != recorded) {
          throw FamilyLinkConflict(FamilyLinkIssue.conflictingKinds, child);
        }
        knownKinds[parent] = recorded;
        singleLinks.add(f);
      }
      final kinds = {for (final p in parents) knownKinds[p] ?? kind};
      if (kinds.length > 1) {
        for (final p in parents.where((p) => !knownKinds.containsKey(p))) {
          (separate[p] ??= {})[child] = kind;
        }
        continue;
      }
      additions[child] = kinds.single;
      for (final f in singleLinks) {
        (moveFrom[f] ??= {}).add(child);
      }
    }
    // The marker is stored on a single-parent record. Do not retroactively
    // mark its other children when just the new links should stay separate.
    final protectNew =
        parents.length == 1 &&
        separateParentage &&
        additions.isNotEmpty &&
        existing?.hasMarriage != true;
    final split =
        protectNew &&
        existing != null &&
        !existing.separateParentage &&
        existing.children.isNotEmpty;
    final target = existing == null || split
        ? Family(newId(), parents.toList())
        : existing;
    if (target != existing) families.add(target);
    if (protectNew) {
      target.separateParentage = true;
    }
    if (marriageDate != null && parents.length == 2) {
      if (target.date.isEmpty && target.datePhrase.isNotEmpty) {
        if (marriageDate != target.datePhrase) {
          target.date = marriageDate;
          target.datePhrase = '';
        }
      } else {
        target.date = marriageDate;
      }
    }
    target.children.addAll(additions);
    for (final entry in separate.entries) {
      final single =
          _implicitFamily({entry.key}) ?? Family(newId(), [entry.key]);
      if (!families.contains(single)) families.add(single);
      single.children.addAll(entry.value);
    }
    for (final entry in moveFrom.entries) {
      entry.key.children.removeWhere((id, _) => entry.value.contains(id));
      if (entry.key.emptyLink) {
        families.remove(entry.key);
      }
    }
    pruneRedundantSiblingLinks();
  }

  Family completeParentsForChild(
    Family family,
    String parent,
    String child, {
    String? kind,
    String? unionId,
  }) {
    if (family.parents.contains(parent)) return family;
    if (!families.contains(family) ||
        family.parents.length != 1 ||
        !family.children.containsKey(child)) {
      throw ArgumentError('Expected a single-parent family with this child');
    }
    if (wouldCycle(parent, child)) {
      throw FamilyLinkConflict(FamilyLinkIssue.cycle, child);
    }
    if (families.any(
      (f) => f.parents.contains(parent) && f.children.containsKey(child),
    )) {
      throw FamilyLinkConflict(FamilyLinkIssue.overlappingParents, child);
    }
    if (family.needsSeparateParentLink(child, kind) ||
        family.hasMarriage && unionId != null && unionId != family.id) {
      throw FamilyLinkConflict(FamilyLinkIssue.overlappingParents, child);
    }
    _checkNewPartnership({...family.parents, parent});
    _checkNewSiblings({parent}, {child});
    if (familyWithParents({parent, child}) != null) {
      throw FamilyLinkConflict(FamilyLinkIssue.incompatibleRoles, child);
    }
    final existingKind = family.children[child];
    if (kind != null && family.conflictsWithKind(child, kind)) {
      connectFamily({parent}, {child}, kind);
      final pair = {...family.parents, parent};
      if (familyWithParents(pair) == null) {
        families.add(Family(newId(), pair.toList()));
      }
      return familiesWithParents({parent})
          .firstWhere((f) => f.children.containsKey(child));
    }
    final parents = [...family.parents, parent];
    Family? pair;
    // A selected marriage identifies its own union. A different marriage
    // of the same couple must never receive this child automatically.
    if (!family.hasMarriage) {
      final unions = familiesWithParents(parents.toSet());
      if (unionId != null) {
        pair = unions.singleWhere((f) => f.id == unionId);
      } else if (unions.length > 1) {
        throw FamilyLinkConflict(FamilyLinkIssue.overlappingParents, child);
      } else {
        pair = unions.singleOrNull;
      }
    }
    final relationship = (kind != null && kind != 'unknown')
        ? kind
        : (existingKind ?? 'birth');
    if (pair == null && family.children.length == 1) {
      family.parents.add(parent);
      family.separateParentage = false;
      family.children[child] = relationship;
      return family;
    }
    family.children.remove(child);
    final target = pair ?? Family(newId(), parents);
    target.children[child] = relationship;
    if (pair == null) families.add(target);
    if (family.emptyLink) {
      families.remove(family);
    }
    return target;
  }

  // Keep the original research context as text, independent of later edits to the tree.
  static void _detachJournalSubject(Json entry, String label) {
    final subject = entry['subject'];
    if (subject == null || subject is String && subject.trim().isEmpty) {
      entry['subject'] = label;
    }
    entry['person'] = '';
  }

  void removePerson(String id) {
    final person = people.remove(id);
    if (person == null) return;
    for (final f in families) {
      f.removeParent(id);
      f.children.remove(id);
    }
    families.removeWhere((f) => f.emptyLink);
    for (final row in journal.where((e) => e['person'] == id)) {
      _detachJournalSubject(row, person.pickerLabel);
    }
  }

  void removeSource(String id) {
    removeCitations({
      for (final citation in citations)
        if (citation['source'] == id) citation['id'] as String,
    });
    sources.removeWhere((s) => s['id'] == id);
  }

  void removeCitations(Set<String> ids) {
    if (ids.isEmpty) return;
    citations.removeWhere((c) => ids.contains(c['id']));
    for (final person in people.values) {
      for (final event in person.events) {
        final refs = strings(event['citations']);
        if (refs.any(ids.contains)) {
          event['citations'] = refs.where((id) => !ids.contains(id)).toList();
        }
      }
    }
  }

  void detachPersonMedia(String personId, String mediaId) {
    final person = people[personId];
    if (person == null) return;
    person.media.removeWhere((id) => id == mediaId);
    if (person.portraitId == mediaId) person.portraitId = null;
  }

  void detachCitationMedia(String citationId, String mediaId) {
    for (final c in citations.where((c) => c['id'] == citationId)) {
      final refs = strings(c['media']);
      if (refs.contains(mediaId)) {
        c['media'] = refs.where((id) => id != mediaId).toList();
      }
    }
  }

  // The catalogue owns the file. Removing the last link only unassigns it.
  void setMediaPeople(String mediaId, Set<String> selected) {
    if (!media.any((m) => m['id'] == mediaId) ||
        !selected.every(people.containsKey)) {
      throw const FormatException('Missing attachment or person');
    }
    for (final p in people.values) {
      if (selected.contains(p.id)) {
        if (!p.media.contains(mediaId)) p.media.add(mediaId);
      } else {
        detachPersonMedia(p.id, mediaId);
      }
    }
  }

  void deleteMedia(String mediaId) {
    for (final p in people.values) {
      detachPersonMedia(p.id, mediaId);
    }
    for (final c in [...sources, ...citations]) {
      final refs = strings(c['media']);
      if (refs.contains(mediaId)) {
        c['media'] = refs..removeWhere((id) => id == mediaId);
      }
    }
    media.removeWhere((m) => m['id'] == mediaId);
  }

  bool hasAncestryCycle() {
    final incoming = {for (final id in people.keys) id: 0};
    final children = <String, Set<String>>{};
    for (final family in families) {
      for (final parent in family.parents) {
        final next = children.putIfAbsent(parent, () => <String>{});
        for (final child in family.children.keys) {
          if (next.add(child)) incoming[child] = incoming[child]! + 1;
        }
      }
    }
    final roots = Queue.of(people.keys.where((id) => incoming[id] == 0));
    var visited = 0;
    while (roots.isNotEmpty) {
      final parent = roots.removeFirst();
      visited++;
      for (final child in children[parent] ?? const <String>{}) {
        incoming[child] = incoming[child]! - 1;
        if (incoming[child] == 0) roots.add(child);
      }
    }
    return visited != people.length;
  }

  bool wouldCycle(String parent, String child) {
    final next = <String, List<String>>{};
    for (final f in families) {
      for (final p in f.parents) {
        (next[p] ??= []).addAll(f.children.keys);
      }
    }
    final seen = <String>{}, todo = [child];
    while (todo.isNotEmpty) {
      final id = todo.removeLast();
      if (id == parent) return true;
      if (seen.add(id)) todo.addAll(next[id] ?? []);
    }
    return false;
  }
}

Json event(String type, String date, [String place = '']) => {
  'id': newId(),
  'type': type,
  'date': date,
  'place': place,
  'citations': <String>[],
};
Atlas demonstration(bool en) {
  final a = Atlas(en ? 'The Novotný family' : 'Rodina Novotných');
  final rows = [
    ['Jan', 'Novotný', '1851', '1927', 'M'],
    ['Anna', 'Svobodová', '1855', '1931', 'F'],
    ['Václav', 'Král', '1854', '1922', 'M'],
    ['Marie', 'Hlávková', '1858', '1939', 'F'],
    ['František', 'Novotný', '1877', '1954', 'M'],
    ['Anežka', 'Králová', '1881', '1963', 'F'],
    ['Josef', 'Malý', '1876', '1917', 'M'],
    ['Karel', 'Novotný', '1905', '1982', 'M'],
    ['Růžena', 'Vacková', '1910', '1989', 'F'],
    ['Emilie', 'Malá', '1900', '1972', 'F'],
    ['Alena', 'Novotná', '1934', '', 'F'],
    ['Pavel', 'Dvořák', '1931', '2009', 'M'],
    ['Eva', 'Dvořáková', '1960', '', 'F'],
    ['Antonín', 'Vacek', '1884', '1960', 'M'],
    ['Kateřina', 'Bílá', '1889', '1975', 'F'],
    ['Ludmila', 'Černá', '1892', '1967', 'F'],
    ['Jiří', 'Černý', '1918', '1995', 'M'],
  ];
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i], id = 'p$i';
    a.people[id] = Person(
      id,
      r[0],
      r[1],
      sex: r[4],
      events: [event('BIRT', r[2]), if (r[3].isNotEmpty) event('DEAT', r[3])],
    );
  }
  void fam(List<int> ps, List<int> cs) {
    a.families.add(
      Family(
        newId(),
        ps.map((i) => 'p$i').toList(),
        children: {for (final c in cs) 'p$c': 'birth'},
      ),
    );
  }

  fam([0, 1], [4]);
  fam([2, 3], [5]);
  fam([4, 5], [7]);
  fam([5, 6], [9]);
  fam([13, 14], [8]);
  fam([7, 8], [10]);
  fam([10, 11], [12]);
  fam([15], [16]);
  // A second documented path through adoption, sharing the same person record.
  a.families.add(Family(newId(), ['p4'], children: {'p9': 'adopted'}));
  a.people['p5']!.maiden = 'Králová';
  a.sources.add({
    'id': 's1',
    'title': en ? 'Birth register, volume I' : 'Matrika narozených, svazek I',
    'archive': en ? 'Fictional municipal archive' : 'Fiktivní obecní archiv',
    'ref': 'N I',
  });
  a.citations.add({
    'id': 'c1',
    'source': 's1',
    'page': '18',
    'url': '',
    'text': en
        ? 'Birth of František, son of Jan and Anna.'
        : 'Narození Františka, syna Jana a Anny.',
    'note': '',
    'media': <String>[],
  });
  a.people['p4']!.events.first['citations'] = ['c1'];
  a.journal.add({
    'id': newId(),
    'title': en
        ? 'Search for the marriage of Josef and Anežka'
        : 'Sňatek Josefa a Anežky',
    'note': en
        ? 'Marriage register, 1895–1899, pages 1–42.'
        : 'Matrika oddaných, 1895–1899, strany 1–42.',
    'status': 'negative',
    'date': '2026-11-30',
    'person': '',
    'subject': a.people['p5']!.pickerLabel,
  });
  return a;
}
