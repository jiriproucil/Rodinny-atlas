import 'dart:convert';

import 'model.dart';
import 'person_relationships.dart';
import 'record_analysis.dart';
import 'record_matching.dart' show recordRefinesYear, recordSameDay;

class RecordDraft {
  RecordDraft(this.atlas);
  final Atlas atlas;
  final List<String> changes = [];
  final List<String> warnings = [];
}

String recordPersonName(ScanPerson p, bool en) => p.name.isEmpty
    ? (p.role.isEmpty ? (en ? 'Unnamed' : 'Beze jména') : p.role)
    : p.name;

// Use the original document order even after a person is skipped or a
// parent/child link is reversed. These labels never enter the saved names.
Map<String, String> recordPersonLabels(Atlas atlas, ScanResult scan, bool en) {
  final labels = <String, String>{};
  final counts = <String, int>{};
  for (final p in scan.people) {
    final base =
        atlas.people[p.targetId]?.pickerLabel ?? recordPersonName(p, en);
    labels[p.id] = base;
    counts[base] = (counts[base] ?? 0) + 1;
  }
  for (final (i, p) in scan.people.indexed) {
    final base = labels[p.id]!;
    if (counts[base] == 1) continue;
    labels[p.id] = [
      base,
      if (p.role.isNotEmpty && p.role != base) p.role,
      '#${i + 1}',
    ].join(' · ');
  }
  return labels;
}

/// The preview owns its records. The caller saves this same draft and any
/// pending attachment bytes together, after the user confirms the changes.
RecordDraft prepareRecordImport(
  Atlas original,
  ScanResult scan, {
  required Json file,
  required String sourceTitle,
  required bool en,
  String? sourceId,
}) {
  final draft = RecordDraft(
    Atlas.read(jsonDecode(jsonEncode(original.toJson())))
      ..revision = original.revision
      ..projectIdentity = original.projectIdentity,
  );
  final preview = _Preview(draft, en, recordPersonLabels(original, scan, en));
  final selected = scan.people.where((p) => p.include).toList();
  if (selected.isEmpty) {
    preview.error(
      'Vyberte alespoň jednu osobu.',
      'Select at least one person.',
    );
  }
  final targets = <String>{};
  final ids = <String>{}, ambiguous = <String>{};
  for (final p in scan.people) {
    if (!ids.add(p.id)) ambiguous.add(p.id);
  }
  for (final p in selected) {
    if (p.id.trim().isEmpty || ambiguous.contains(p.id)) {
      preview.error(
        'Osoby na dokladu nelze jednoznačně odlišit.',
        'People in the record cannot be distinguished.',
      );
    }
    if (p.targetId case final id?) {
      if (!original.people.containsKey(id)) {
        preview.error(
          'Cílová osoba už v projektu není.',
          'The selected person no longer exists.',
        );
      }
      if (!targets.add(id)) {
        final name = original.people[id]!.pickerLabel;
        preview.error(
          'Stejná karta je vybraná vícekrát · $name',
          'The same profile was selected more than once · $name',
        );
      }
    }
  }
  preview.document(file, sourceTitle.trim(), sourceId);
  for (final p in selected) {
    preview.person(p);
  }
  // Evaluate ancestry before partnership / sibling checks irrespective of
  // the order in which the source listed them.
  final links = scan.links.where((l) => l.include);
  for (final link in links.where((l) => l.kind == 'parent')) {
    preview.relationship(link);
  }
  for (final link in links.where((l) => l.kind != 'parent')) {
    preview.relationship(link);
  }
  final conflicts = PersonRelationships.addedSiblingParents(
    original.families,
    draft.atlas.families,
  );
  if (conflicts.isNotEmpty) {
    final (parent, child) = conflicts.first;
    final pair =
        '${draft.atlas.people[parent]!.name} – ${draft.atlas.people[child]!.name}';
    preview.error(
      'Nová vazba by z rodiče udělala současně sourozence · $pair',
      'A parent would also be a sibling · $pair',
    );
  }
  draft.atlas.validate();
  return draft;
}

final _whitespace = RegExp(r'\s+');
String _normal(String text) =>
    text.trim().toLowerCase().replaceAll(_whitespace, ' ');

bool _sameDate(String a, String b) =>
    _normal(a) == _normal(b) || recordSameDay(a.trim(), b.trim());

class _Preview {
  _Preview(this.draft, this.en, this.labels);
  final Map<String, String> labels;
  final RecordDraft draft;
  final bool en;
  Atlas get atlas => draft.atlas;
  final people = <String, Person>{};
  late final String fileId;
  late final Json source;

  String t(String cs, String english) => en ? english : cs;
  Never error(String cs, String english) =>
      throw FormatException(t(cs, english));

  void document(Json file, String title, String? sourceId) {
    for (final key in ['id', 'name', 'hash']) {
      if (file[key] is! String || (file[key] as String).trim().isEmpty) {
        error('Chybí údaje o souboru.', 'File details are incomplete.');
      }
    }
    final existing = atlas.media
        .where((m) => m['id'] == file['id'])
        .firstOrNull;
    final same = atlas.media.where((m) => m['hash'] == file['hash']).toList();
    if (existing != null && existing['hash'] != file['hash']) {
      error(
        'Obsah vybraného souboru se změnil.',
        'The selected file has changed.',
      );
    }
    if (existing == null && same.length > 1) {
      error(
        'Doklad je v projektu vícekrát. Vyberte konkrétní soubor.',
        'There are multiple copies of the document. Choose a specific file.',
      );
    }
    final found = existing ?? same.singleOrNull;
    fileId = found?['id'] ?? file['id'];
    final name = found?['name'] ?? file['name'];
    if (found == null) {
      if (atlas.allFiles.any((m) => m['id'] == fileId)) {
        error(
          'Identifikátor souboru je už použitý.',
          'File ID is already in use.',
        );
      }
      atlas.media.add({
        'id': fileId,
        'name': name,
        'hash': file['hash'],
        if (file['caption'] is String) 'caption': file['caption'],
      });
      draft.changes.add(t('Přidat soubor · $name', 'Add file · $name'));
    }
    if (sourceId != null) {
      source =
          atlas.sources.where((s) => s['id'] == sourceId).firstOrNull ??
          error(
            'Vybraný pramen už neexistuje.',
            'The selected source no longer exists.',
          );
    } else {
      if (title.isEmpty) {
        error('Doplňte název pramene.', 'Enter the source title.');
      }
      // A title alone does not distinguish records in two different archives.
      final matches = atlas.sources
          .where(
            (s) =>
                _normal(s['title'] ?? '') == _normal(title) &&
                strings(s['media']).contains(fileId),
          )
          .toList();
      if (matches.length > 1) {
        error(
          'Vyberte konkrétní pramen · $title',
          'Choose a specific source · $title',
        );
      }
      if (matches.isEmpty) {
        source = {
          'id': newId(),
          'title': title,
          'media': [fileId],
        };
        atlas.sources.add(source);
        draft.changes.add(
          t('Nový pramen · $title · $name', 'New source · $title · $name'),
        );
      } else {
        source = matches.single;
      }
    }
    final files = strings(source['media']);
    if (!files.contains(fileId)) {
      source['media'] = [...files, fileId];
      final label = [
        source['title'],
        source['abbr'],
        source['author'],
        title,
        source['id'],
      ].whereType<String>().firstWhere((s) => s.trim().isNotEmpty);
      draft.changes.add(
        t(
          'Připojit soubor k prameni · $label · $name',
          'Link file to source · $label · $name',
        ),
      );
    }
  }

  void person(ScanPerson item) {
    final given = item.given.trim(), surname = item.surname.trim();
    final sex = item.sex.trim().toUpperCase();
    final current = atlas.people[item.targetId];
    final name = labels[item.id]!;
    if (current == null && given.isEmpty && surname.isEmpty) {
      error(
        'Nová osoba musí mít jméno nebo příjmení.',
        'Enter a given name or surname for the new person.',
      );
    }
    final p = current ?? Person(newId(), given, surname);
    if (current == null) {
      if (atlas.people.values.any(
        (q) => fold(_normal(q.name)) == fold(_normal(p.name)),
      )) {
        draft.warnings.add(
          t(
            'Možný jmenovec. Vznikne další karta · $name',
            'Possible duplicate. A separate profile will be created · $name',
          ),
        );
      }
      atlas.people[p.id] = p;
      draft.changes.add(t('Nová osoba · $name', 'New person · $name'));
    }
    people[item.id] = p;
    if (item.includeDetails) {
      void fill(
        String label,
        String previous,
        String next,
        void Function(String) put, {
        String Function(String)? format,
      }) {
        if (next.isEmpty || _normal(next) == _normal(previous)) return;
        String display(String value) => format?.call(value) ?? value;
        if (previous.trim().isNotEmpty) {
          draft.warnings.add(
            '$name · $label · ${t("ponecháno", "kept")} ${display(previous)} · ${t("doklad uvádí", "record shows")} ${display(next)}',
          );
          return;
        }
        put(next);
        draft.changes.add('$name · $label · ${display(next)}');
      }

      fill(t('Jméno', 'Given name'), p.given, given, (s) => p.given = s);
      fill(t('Příjmení', 'Surname'), p.surname, surname, (s) => p.surname = s);
      fill(
        t('Rodné příjmení', 'Birth surname'),
        p.maiden,
        item.maiden.trim(),
        (s) => p.maiden = s,
      );
      if (const {'M', 'F', 'X'}.contains(sex)) {
        fill(
          t('Pohlaví', 'Sex'),
          p.sex.toUpperCase() == 'U' ? '' : p.sex,
          sex,
          (s) => p.sex = s,
          format: (v) => switch (v) {
            'F' => t('Žena', 'Female'),
            'M' => t('Muž', 'Male'),
            'X' => t('Jiné', 'Other'),
            _ => v,
          },
        );
      }
    }
    if (!p.media.contains(fileId)) {
      p.media.add(fileId);
      draft.changes.add(
        t(
          'Připojit doklad ke kartě · $name',
          'Link document to profile · $name',
        ),
      );
    }
    for (final e in item.events.where((e) => e.include)) {
      addEvent(p, item, e);
    }
  }

  void addEvent(Person p, ScanPerson owner, ScanEvent proposal) {
    final type = proposal.type.trim().toUpperCase();
    final facts = {
      'date': proposal.date.trim(),
      'place': proposal.place.trim(),
      'value': proposal.value.trim(),
      'detail': proposal.detail.trim(),
    }..removeWhere((_, s) => s.isEmpty);
    final label = switch (type) {
      'BIRT' => t('Narození', 'Birth'),
      'DEAT' => t('Úmrtí', 'Death'),
      'RESI' => t('Bydliště', 'Residence'),
      'BAPM' || 'CHR' => t('Křest', 'Baptism'),
      'BURI' => t('Pohřeb', 'Burial'),
      'OCCU' => t('Povolání', 'Occupation'),
      'EDUC' => t('Vzdělání', 'Education'),
      'EMIG' => t('Emigrace', 'Emigration'),
      'IMMI' => t('Imigrace', 'Immigration'),
      _ => t('Událost', 'Event'),
    };
    final summary = [labels[owner.id]!, label, ...facts.values].join(' · ');
    void skip(String reason) => draft.warnings.add('$summary · $reason');
    if (!scanEventTypes.contains(type) ||
        facts.isEmpty ||
        isNegatedEvent({'type': type, ...facts})) {
      skip(
        t(
          'Neúplná nebo nepodporovaná událost byla vynechána.',
          'Skipped an incomplete or unsupported event.',
        ),
      );
      return;
    }
    final candidates = p.events.where((e) => e['type'] == type).toList();
    final unique = type == 'BIRT' || type == 'DEAT';
    // Never use a denial as positive evidence. An existing date phrase can
    // be the only recorded date, even though the plain date field is empty.
    String prior(Json e, String key) => _normal(e[key] ?? '');
    bool matches(Json e, MapEntry<String, String> field) {
      final stored = prior(e, field.key);
      if (field.key == 'date') {
        return _sameDate(
          stored.isEmpty ? prior(e, 'datePhrase') : stored,
          field.value,
        );
      }
      return stored == _normal(field.value);
    }

    bool blank(Json e, String key) =>
        prior(e, key).isEmpty &&
        (key != 'date' || prior(e, 'datePhrase').isEmpty);
    bool morePrecise(Json e, MapEntry<String, String> field) =>
        unique &&
        field.key == 'date' &&
        prior(e, 'datePhrase').isEmpty &&
        recordRefinesYear(prior(e, 'date'), field.value);
    final positive = candidates.where((e) => !isNegatedEvent(e)).toList();
    final same = positive.where(
      (e) => facts.entries.every((f) => matches(e, f)),
    );
    // A repeated event such as residence needs a common fact. A single
    // existing birth or death can be completed using non-overlapping data.
    final compatible = same.isNotEmpty
        ? same
        : positive.where(
            (e) =>
                (unique || facts.entries.any((f) => matches(e, f))) &&
                facts.entries.every(
                  (f) => blank(e, f.key) || matches(e, f) || morePrecise(e, f),
                ),
          );
    if (compatible.length > 1 ||
        (compatible.isEmpty &&
            candidates.isNotEmpty &&
            (unique || candidates.any(isNegatedEvent)))) {
      skip(
        t(
          'Nejednoznačný nebo rozporný údaj. Stávající zápis zůstal beze změny.',
          'Ambiguous or conflicting event. The existing record was kept.',
        ),
      );
      return;
    }
    final target = compatible.firstOrNull;
    final record = target ?? event(type, '');
    final filled = {
      for (final f in facts.entries)
        if (blank(record, f.key) || morePrecise(record, f)) f.key: f.value,
    };
    final previousDate = prior(record, 'date');
    record.addAll(filled);
    if (target == null) p.events.add(record);
    final page = proposal.page.trim().isEmpty
        ? owner.page.trim()
        : proposal.page.trim();
    final excerpt = proposal.evidence.trim().isEmpty
        ? owner.evidence.trim()
        : proposal.evidence.trim();
    final cid = _citation(page, excerpt);
    final refs = strings(record['citations']);
    final linked = !refs.contains(cid);
    if (linked) record['citations'] = [...refs, cid];
    if (target != null && filled.isEmpty && !linked) {
      skip(t('Událost už má tuto citaci.', 'This citation is already linked.'));
      return;
    }
    final action = target == null
        ? t('Přidat', 'Add')
        : filled.isEmpty
        ? t('Připojit citaci', 'Link citation')
        : t('Doplnit', 'Complete');
    draft.changes.add(
      [
        action,
        summary,
        if (previousDate.isNotEmpty && filled.containsKey('date'))
          t('Upřesnění roku $previousDate', 'Refines year $previousDate'),
        if (page.isNotEmpty) '${t("str.", "p.")} $page',
        if (excerpt.isNotEmpty) '„$excerpt“',
      ].join(' · '),
    );
  }

  String _citation(String page, String excerpt) {
    // Do not change another person's citation to point to a different file.
    for (final c in atlas.citations) {
      if (c['source'] == source['id'] &&
          (c['page'] ?? '') == page &&
          (c['text'] ?? '') == excerpt &&
          strings(c['media']).contains(fileId)) {
        return c['id'];
      }
    }
    final id = newId();
    atlas.citations.add({
      'id': id,
      'source': source['id'],
      'page': page,
      'text': excerpt,
      'url': '',
      'note': '',
      'media': [fileId],
    });
    return id;
  }

  void relationship(ScanLink link) {
    final from = people[link.from], to = people[link.to];
    if (from == null || to == null) {
      draft.warnings.add(
        t(
          'Vazba byla vynechána, protože nejsou vybrané obě osoby.',
          'Skipped a relationship because both people must be selected.',
        ),
      );
      return;
    }
    final a = from.id, b = to.id;
    final first = labels[link.from]!, second = labels[link.to]!;
    final pair = link.kind == 'parent'
        ? '${t("Rodič", "Parent")} · $first   /   ${t("Dítě", "Child")} · $second'
        : '$first – $second';
    if (a == b || !scanLinkTypes.contains(link.kind)) {
      error('Neplatná vazba · $pair', 'Invalid relationship · $pair');
    }
    final kind = switch (link.kind) {
      'parent' => '',
      'sibling' => t('Sourozenci', 'Siblings'),
      'spouse' => t('Sňatek', 'Marriage'),
      _ => t('Partnerství', 'Partnership'),
    };
    final title = kind.isEmpty ? pair : '$kind · $pair';
    void duplicate() => draft.warnings.add(
      '$title · ${t("Vazba už existuje.", "Already linked.")}',
    );
    Never conflict() => error(
      'Neslučitelné rodinné vazby · $title',
      'Incompatible family roles · $title',
    );
    final partners = atlas.familiesWithParents({a, b}).toList();
    final siblings = atlas.siblingsOf(a).contains(b);
    try {
      if (link.kind == 'parent') {
        if (atlas.families.any(
          (f) => f.parents.contains(a) && f.children.containsKey(b),
        )) {
          duplicate();
          return;
        }
        if (partners.isNotEmpty || siblings) conflict();
        if (atlas.wouldCycle(a, b)) {
          error(
            'Vazba tvoří cyklus předků · $title',
            'Relationship creates an ancestry cycle · $title',
          );
        }
        // One parent does not establish a union or biological parentage.
        atlas.connectFamily({a}, {b}, 'unknown', separateParentage: true);
      } else {
        if (atlas.wouldCycle(a, b) || atlas.wouldCycle(b, a)) conflict();
        if (link.kind == 'sibling') {
          if (partners.isNotEmpty) conflict();
          if (siblings) {
            duplicate();
            return;
          }
          atlas.families.add(
            Family(newId(), [], children: {a: 'unknown', b: 'unknown'}),
          );
        } else {
          if (siblings) conflict();
          if (partners.isEmpty) {
            // A save reconciles unmarked single-parent links. Do not silently
            // attach their children to a newly discovered partnership.
            final singles = atlas.families.where(
              (f) =>
                  f.parents.length == 1 &&
                  !f.hasMarriage &&
                  !f.separateParentage,
            );
            final shared = {
              for (final f in singles)
                if (f.parents.single == a) ...f.children.keys,
            };
            if (singles.any(
              (f) =>
                  f.parents.single == b && f.children.keys.any(shared.contains),
            )) {
              error(
                'Nejprve ověřte, ke kterému svazku patří společné děti · $pair',
                'Check the union for the shared children first · $pair',
              );
            }
            atlas.connectFamily({a, b}, {}, 'unknown');
          } else if (link.kind == 'partner') {
            duplicate();
            return;
          }
          if (link.kind == 'spouse') {
            final date = link.date.trim();
            final union = atlas.familiesWithParents({a, b}).singleOrNull;
            if (union == null) {
              draft.warnings.add(
                t(
                  'Více svazků stejné dvojice. Sňatek vynechán · $pair',
                  'Multiple unions for the couple. Skipped the marriage · $pair',
                ),
              );
              return;
            }
            if (date.isNotEmpty &&
                union.dateLabel.isNotEmpty &&
                !_sameDate(date, union.dateLabel)) {
              draft.warnings.add(
                t(
                  'Ponecháno datum sňatku ${union.dateLabel}, doklad uvádí $date · $pair',
                  'Kept marriage date ${union.dateLabel}, document shows $date · $pair',
                ),
              );
              return;
            }
            if (union.hasMarriage &&
                (date.isEmpty || union.dateLabel.isNotEmpty)) {
              duplicate();
              return;
            }
            union.marriageAffirmed = true;
            if (date.isNotEmpty) union.date = date;
          }
        }
      }
    } on FamilyLinkConflict {
      conflict();
    }
    draft.changes.add(
      [
        title,
        if (link.kind == 'spouse' && link.date.trim().isNotEmpty)
          link.date.trim(),
        if (link.page.trim().isNotEmpty)
          '${t("str.", "p.")} ${link.page.trim()}',
        if (link.evidence.trim().isNotEmpty) '„${link.evidence.trim()}“',
      ].join(' · '),
    );
  }
}
