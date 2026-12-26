part of 'main.dart';

class _DeathEntry {
  _DeathEntry(Person? person) : initiallyMarked = person?.isDeceased ?? false {
    final death = person?.death;
    denied = death != null && isNegatedEvent(death);
    original = denied ? null : death;
    hasOtherRecord =
        person?.events.any(
          (e) => !identical(e, original) && Person.recordsDeath(e),
        ) ??
        false;
  }

  late final Json? original;
  final bool initiallyMarked;
  late final bool denied, hasOtherRecord;
  late bool marked = initiallyMarked;

  // An undated marker or a lone date can be undone here. Records with
  // independent evidence can be edited individually in Life events.
  late final documented =
      original != null &&
      original!.entries.any((e) {
        if (const {'id', 'type', 'date', 'occurred'}.contains(e.key)) {
          return false;
        }
        if (e.key == 'value' && e.value == 'Y') {
          return false;
        }
        return e.value != null &&
            e.value != '' &&
            e.value != false &&
            !(e.value is List && (e.value as List).isEmpty);
      });

  Widget input(TextEditingController date, String label, Tr t) =>
      StatefulBuilder(
        builder: (context, set) {
          final locked = hasOtherRecord || (initiallyMarked && documented);
          final checkbox = CheckboxListTile(
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(t('Zemřel/a', 'Deceased')),
            value: marked,
            onChanged: locked
                ? null
                : (value) => set(() {
                    marked = value == true;
                    if (!marked) date.clear();
                  }),
          );
          final field = TextFormField(
            controller: date,
            decoration: InputDecoration(labelText: label),
            onChanged: (value) {
              if (!marked && value.trim().isNotEmpty) set(() => marked = true);
            },
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  if (constraints.maxWidth < 360 * scale) {
                    return Column(children: [field, checkbox]);
                  }
                  return Row(
                    children: [
                      Expanded(child: field),
                      const SizedBox(width: 8),
                      SizedBox(width: 135 * scale, child: checkbox),
                    ],
                  );
                },
              ),
              if (denied)
                Text(
                  t(
                    'Původní zápis úmrtí popírá. Potvrzené úmrtí se uloží samostatně, původní zápis i doklady zůstanou zachované.',
                    'An existing record denies the death. A confirmed death will be saved separately, keeping the original record and its evidence.',
                  ),
                ),
              if (locked)
                Text(
                  t(
                    'Podrobnosti o úmrtí nebo pohřbu můžete upravit v životních událostech.',
                    'You can edit death or burial records under Life events.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          );
        },
      );

  Json? saved(String date, String? phrase) {
    final old = original;
    if (date == (old?['date'] ?? '') &&
        (phrase ?? '') == (old?['datePhrase'] ?? '') &&
        marked == initiallyMarked) {
      return old;
    }
    if (!marked) return null;
    if (old == null && hasOtherRecord && date.isEmpty) return null;
    final e = {
      ...(old ?? event('DEAT', date)),
      'date': date,
      'datePhrase': ?phrase,
    };
    if (date.isEmpty && !documented && e['value'] == null) {
      e['occurred'] = true;
    }
    return e;
  }
}

extension _People on _HomeState {
  String eventLabel(String key) =>
      ({
        'BIRT': t('Narození', 'Birth'),
        'DEAT': t('Úmrtí', 'Death'),
        'RESI': t('Bydliště', 'Residence'),
        'MARR': t('Sňatek', 'Marriage'),
        'BAPM': t('Křest', 'Baptism'),
        'CHR': t('Křest', 'Christening'),
        'BURI': t('Pohřeb', 'Burial'),
        'OCCU': t('Povolání', 'Occupation'),
        'EDUC': t('Vzdělání', 'Education'),
        'EMIG': t('Emigrace', 'Emigration'),
        'IMMI': t('Imigrace', 'Immigration'),
        'EVEN': t('Událost', 'Event'),
      })[key] ??
      key;
  Future<Person?> personForm({
    Person? old,
    Widget? extra,
    String? Function()? validateFamily,
    void Function(Atlas, Person)? apply,
  }) async {
    final birth = old?.birth, deathEntry = _DeathEntry(old);
    final death = deathEntry.original;
    final deathLabel = t(
      'Datum úmrtí (i přibližné)',
      'Death date (may be approximate)',
    );
    final revision = data.revision;
    final sexOptions = {
      'U': t('Neuvedeno', 'Unspecified'),
      'F': t('Žena', 'Female'),
      'M': t('Muž', 'Male'),
      'X': t('Jiné', 'Other'),
    };
    if (old != null && old.sex.isNotEmpty) {
      sexOptions.putIfAbsent(old.sex, () => old.sex);
    }
    Person readPerson(Map<String, String> result) {
      final updatedDeath = deathEntry.saved(
        result['death']!,
        result['deathPhrase'],
      );
      return Person(
        old?.id ?? newId(),
        result['given']!,
        result['surname']!,
        suffix: result['suffix'] ?? '',
        maiden: result['maiden']!,
        note: result['note']!,
        sex: result['sex']!,
        events: [
          for (final e in old?.events ?? <Json>[])
            if (identical(e, birth))
              {
                ...e,
                'date': result['birth']!,
                'place': result['birthPlace']!,
                if (result.containsKey('birthPhrase'))
                  'datePhrase': result['birthPhrase'],
              }
            else if (identical(e, death))
              ?updatedDeath
            else
              e,
          if (birth == null &&
              (result['birth']!.isNotEmpty || result['birthPlace']!.isNotEmpty))
            event('BIRT', result['birth']!, result['birthPlace']!),
          if (death == null) ?updatedDeath,
        ],
        media: old?.media.toList(),
      );
    }

    late Person person;
    Atlas? proposed;
    final result = await editForm(
      context,
      t,
      old == null
          ? t('Nová osoba', 'New person')
          : t('Upravit osobu', 'Edit person'),
      [
        Field('given', t('Jméno', 'Given name'), initial: old?.given ?? ''),
        Field('surname', t('Příjmení', 'Surname'), initial: old?.surname ?? ''),
        if (old?.suffix.isNotEmpty == true)
          Field(
            'suffix',
            t('Přídomek za jménem', 'Name suffix'),
            initial: old!.suffix,
          ),
        Field(
          'maiden',
          t('Rodné příjmení', 'Birth surname'),
          initial: old?.maiden ?? '',
        ),
        Field(
          'sex',
          t('Pohlaví', 'Sex'),
          initial: old?.sex.isNotEmpty == true ? old!.sex : 'U',
          choices: sexOptions,
        ),
        Field(
          'birth',
          t('Datum narození (i přibližné)', 'Birth date (may be approximate)'),
          initial: birth?['date'] ?? '',
        ),
        Field(
          'birthPlace',
          t('Místo narození', 'Place of birth'),
          initial: old?.birthPlace ?? '',
        ),
        if ((birth?['datePhrase'] ?? '') != '')
          Field(
            'birthPhrase',
            t('Slovní zápis data narození', 'Original birth date wording'),
            initial: birth!['datePhrase'],
          ),
        Field(
          'death',
          deathLabel,
          initial: death?['date'] ?? '',
          inputBuilder: (controller) =>
              deathEntry.input(controller, deathLabel, t),
        ),
        if ((death?['datePhrase'] ?? '') != '')
          Field(
            'deathPhrase',
            t('Slovní zápis data úmrtí', 'Original death date wording'),
            initial: death!['datePhrase'],
          ),
        Field(
          'note',
          t('Poznámka nebo vzpomínka', 'Note or memory'),
          initial: old?.note ?? '',
          lines: 3,
        ),
      ],
      extra: extra,
      save: (_) {
        final next = proposed;
        if (next == null) {
          // A nested parent is saved only with the main person.
          vault.checkRevision(revision);
          return;
        }
        vault.save(next);
        redraw(() => data = next);
      },
      validate: (values) {
        if (values['given']!.isEmpty && values['surname']!.isEmpty) {
          return t(
            'Vyplňte jméno nebo příjmení.',
            'Enter a first or last name.',
          );
        }
        final issue = validateFamily?.call();
        if (issue != null) return issue;
        person = readPerson(values);
        if (apply != null) {
          final next = draftProject();
          try {
            apply(next, person);
          } on FamilyLinkConflict catch (e) {
            return conflictMessage(next, e);
          }
          proposed = next;
        }
        return null;
      },
      confirmSave: (ctx, _) async {
        final next = proposed;
        if (next != null &&
            (!await reviewSiblingParents(ctx, next.people, next.families) ||
                !ctx.mounted)) {
          return false;
        }
        final fullName = fold(person.name);
        if (!(next ?? data).people.values.any(
          (q) => q.id != person.id && fold(q.name) == fullName,
        )) {
          return true;
        }
        return confirm(
          ctx,
          t,
          t('Možná shoda', 'Possible duplicate'),
          t(
            'V projektu už je osoba tohoto jména. Uložit jako samostatnou osobu?',
            'A person with this name already exists. Save as a separate person?',
          ),
        );
      },
    );
    if (result == null || !mounted) return null;
    return person;
  }

  Future<Person?> newPersonForm(
    _NewPersonFamily family,
    void Function(Atlas, Person) apply,
  ) => personForm(
    apply: apply,
    extra: _FamilyFields(data, family, t, () => personForm()),
    validateFamily: () => family.issue(data, t),
  );

  Future<bool> reviewSiblingParents(
    BuildContext ctx,
    Map<String, Person> people,
    List<Family> families,
  ) async {
    final overlaps = PersonRelationships.addedSiblingParents(
      data.families,
      families,
    );
    if (overlaps.isEmpty) return true;
    return confirm(
      ctx,
      t,
      t('Sourozenec a rodič zároveň?', 'Both sibling and parent?'),
      [
        for (final (parent, child) in overlaps)
          '${people[parent]!.pickerLabel} → ${people[child]!.pickerLabel}',
        '',
        t(
          'První osoba bude rodičem druhé a zároveň jejím sourozencem. Uložte obě vazby jen tehdy, pokud jsou doložené.',
          'The first person will be both a parent and a sibling of the second. Save both relationships only if documented.',
        ),
      ].join('\n'),
      action: t('Uložit obě vazby', 'Save both relationships'),
    );
  }

  Future<bool> commitFamily(void Function(Atlas) change) async {
    final next = draftProject();
    change(next);
    if (!await reviewSiblingParents(context, next.people, next.families) ||
        !mounted) {
      return false;
    }
    vault.save(next);
    redraw(() => data = next);
    return true;
  }

  Future<void> editPerson(Person person) async {
    final draft = PersonRelationships(data, person.id);
    await personForm(
      old: person,
      extra: _EditFamilyFields(draft, t),
      apply: (next, edited) {
        final families = draft.buildFamilies(allowSiblingParent: true);
        next.people[edited.id] = edited;
        next.families
          ..clear()
          ..addAll(families);
      },
    );
  }

  Future<void> addPerson() async {
    final family = _NewPersonFamily();
    final p = await newPersonForm(family, family.save);
    if (p == null) return;
    message(t('Osoba uložena', 'Person saved'));
    if (tab == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        treeKey.currentState?.select(p.id);
      });
    }
  }

  Widget peopleList() {
    final short = shortDialog(context);
    final linkLabel = t('Propojit rodinu', 'Link a family');
    final addLink = data.people.length < 2 ? null : () => guard(linkFamily);
    final ids = data.search(query)
      ..sort(
        (a, b) =>
            fold(data.people[a]!.surname)
                .compareTo(fold(data.people[b]!.surname)),
      );
    return Column(
      children: [
        Padding(
          padding: short ? const EdgeInsets.all(4) : const EdgeInsets.all(14),
          child: TextField(
            decoration: InputDecoration(
              labelText: t(
                'Hledat jméno nebo rodné příjmení',
                'Find a name or birth surname',
              ),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: short
                  ? IconButton(
                      onPressed: addLink,
                      tooltip: linkLabel,
                      icon: const Icon(Icons.family_restroom),
                    )
                  : null,
            ),
            onChanged: (v) => redraw(() => query = v),
          ),
        ),
        if (!short)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 14),
              child: OutlinedButton.icon(
                onPressed: addLink,
                icon: const Icon(Icons.family_restroom),
                label: Text(linkLabel),
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            itemCount: ids.length,
            itemBuilder: (context, i) {
              final p = data.people[ids[i]]!;
              return ListTile(
                leading: PersonAvatar(p, t),
                title: Text(
                  p.name,
                  style: const TextStyle(
                    fontFamily: 'AtlasSerif',
                    fontSize: 17,
                  ),
                ),
                subtitle: Text(
                  [
                    p.years,
                    if (p.maiden.isNotEmpty) p.maiden,
                    if (p.birthPlace.isNotEmpty) p.birthPlace,
                  ].join(' · '),
                ),
                trailing: IconButton(
                  tooltip: t('Odstranit osobu', 'Delete person'),
                  color: Theme.of(context).colorScheme.error,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => guard(() async {
                    await deletePerson(context, p);
                  }),
                ),
                onTap: () => guard(() => profile(p.id)),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<bool> deletePerson(BuildContext ctx, Person person) async {
    final confirmed = await confirm(
      ctx,
      t,
      t('Odstranit osobu?', 'Delete person?'),
      '${person.name}\n${t("Odstraní se její údaje a vazby v tomto projektu.", "This removes their facts and relationships from this project.")}',
      action: t('Odstranit', 'Delete'),
    );
    if (!confirmed || !mounted) return false;
    commit((a) => a.removePerson(person.id));
    return true;
  }

  Future<void> relation(String id, String mode) async {
    // Imported person and family IDs are arbitrary, including "__new".
    final newPerson = newId(), newFamily = newId();
    final existing = {
      for (final p in data.people.values.where((p) => p.id != id))
        p.id: p.pickerLabel,
    };
    final choice = await choose(
      context,
      t,
      t('Připojit příbuzného', 'Link a relative'),
      {newPerson: t('＋ Založit novou osobu', '＋ Create a person'), ...existing},
      search: true,
    );
    if (choice == null || !mounted) return;
    String? unit;
    var separateParentage = false;
    var type = 'birth';
    if (mode != 'partner') {
      final units =
          (mode == 'child'
                  ? data.families.where((f) => f.parents.contains(id))
                  : data.families.where(
                      (f) =>
                          f.children.containsKey(id) && f.parents.length == 1,
                    ))
              .toList();
      final opts = {
        for (final (i, f) in units.indexed)
          f.id: [
            f.parents.map((s) => data.people[s]!.name).join(' + '),
            if (f.dateLabel.isNotEmpty) f.dateLabel,
            if (units.length > 1) '${t("Rodina", "Family")} ${i + 1}',
          ].join(' · '),
        newFamily: t('Samostatná rodičovská vazba', 'Separate parent family'),
      };
      unit = opts.length == 1
          ? newFamily
          : await choose(
              context,
              t,
              t('Do které rodiny?', 'Which family?'),
              opts,
            );
      if (unit == null || !mounted) return;
      separateParentage =
          units.isNotEmpty &&
          (unit == newFamily ||
              mode == 'child' &&
                  units.any((f) => f.id == unit && f.parents.length == 1));
      type =
          await choose(
            context,
            t,
            t('Typ vztahu k dítěti', 'Child relationship type'),
            {
              for (final k in ['birth', 'adopted', 'foster', 'other'])
                k: kind(k),
            },
          ) ??
          '';
      if (type.isEmpty || !mounted) return;
      if (mode == 'parent' && unit != newFamily) {
        final selected = units.firstWhere((f) => f.id == unit);
        if (selected.needsSeparateParentLink(id, type)) {
          final reason = selected.children.length > 1
              ? t(
                  'K tomuto sňatku patří i další děti.',
                  'Other children are linked to this marriage.',
                )
              : t(
                  'Rodiče mají k dítěti různé typy vztahu.',
                  'The parents have different relationships to this child.',
                );
          final child = data.people[id]!.pickerLabel;
          final accepted = await confirm(
            context,
            t,
            t('Uložit vazbu samostatně?', 'Save a separate parent link?'),
            t(
              '$reason Nová vazba se uloží jen k dítěti $child. Původní sňatek a vazby zůstanou beze změny.',
              '$reason Only $child will be linked to the new parent. The marriage and existing relationships will stay unchanged.',
            ),
            action: t('Uložit samostatně', 'Save separately'),
          );
          if (!accepted || !mounted) return;
          unit = newFamily;
          separateParentage = true;
        }
      }
    }
    final draft = _NewPersonFamily(
      lockedParent: mode == 'child' ? id : null,
      forChild: mode == 'parent' ? id : null,
      forPartner: mode == 'partner' ? id : null,
    );
    if (mode == 'child') {
      final known = data.families.where((f) => f.id == unit).firstOrNull;
      draft.selectedFamilyId = known?.id;
      draft.parents.addAll([
        data.people[id]!,
        ...?known?.parents
            .where((pid) => pid != id)
            .map((pid) => data.people[pid]!),
      ]);
    }
    String? unionId;
    void saveRelative(Atlas a, Person p) {
      if (choice == newPerson) {
        draft.save(
          a,
          p,
          kind: mode == 'child' ? type : 'birth',
          createFamily: mode == 'child' && unit == newFamily,
          separateParentage: mode == 'child' && separateParentage,
        );
        if (mode == 'child') return;
      }
      if (mode == 'partner') {
        if (a.families.any(
          (f) => f.parents.contains(id) && f.parents.contains(p.id),
        )) {
          throw FormatException(
            t('Partnerství již existuje', 'Partnership already exists'),
          );
        }
        a.connectFamily({id, p.id}, {}, 'unknown');
        return;
      }
      final parent = mode == 'child' ? id : p.id,
          child = mode == 'child' ? p.id : id;
      if (a.families.any(
        (g) => g.parents.contains(parent) && g.children.containsKey(child),
      )) {
        throw FormatException(
          t('Vazba již existuje', 'Relationship already exists'),
        );
      }
      final selected = a.families.where((f) => f.id == unit).firstOrNull;
      if (mode == 'parent' && unit != newFamily) {
        if (a.wouldCycle(parent, child)) {
          throw FamilyLinkConflict(FamilyLinkIssue.cycle, child);
        }
        a.completeParentsForChild(
          selected!,
          parent,
          child,
          kind: type,
          unionId: unionId,
        );
      } else {
        final f = selected ?? Family(newId(), [parent]);
        if (selected == null) a.families.add(f);
        a.connectFamily(
          f.parents.toSet(),
          {child},
          type,
          targetFamily: f,
          separateParentage: separateParentage,
        );
      }
    }

    if (choice == newPerson) {
      await newPersonForm(draft, saveRelative);
      return;
    }
    final p = data.people[choice];
    if (p == null || !mounted) return;
    if (mode == 'parent' && unit != newFamily) {
      final single = data.families.firstWhere((f) => f.id == unit);
      final unions = data.familiesWithParents({
        ...single.parents,
        p.id,
      }).toList();
      if (!single.hasMarriage &&
          !single.conflictsWithKind(id, type) &&
          unions.length > 1) {
        unionId = await choose(
          context,
          t,
          t(
            'Do kterého svazku patří dítě?',
            'Which union does the child belong to?',
          ),
          {
            for (final (i, f) in unions.indexed)
              f.id: [
                '${t("Rodina", "Family")} ${i + 1}',
                if (f.dateLabel.isNotEmpty) f.dateLabel,
              ].join(' · '),
          },
        );
        if (unionId == null || !mounted) return;
      }
    }
    await commitFamily((a) => saveRelative(a, p));
  }

  Future<void> changeFamily(String fid, String id) async {
    final f = data.families.firstWhere((f) => f.id == fid),
        asChild = f.children.containsKey(id);
    if (f.siblingGroup) {
      if (await confirm(
        context,
        t,
        t('Odebrat sourozeneckou vazbu?', 'Remove sibling link?'),
        f.children.keys.map((pid) => data.people[pid]!.name).join(', '),
      )) {
        commit((a) {
          final group = a.families.firstWhere((g) => g.id == fid);
          group.children.remove(id);
          if (group.emptyLink) a.families.remove(group);
        });
      }
      return;
    }
    final action = await choose(
      context,
      t,
      t('Upravit rodinnou vazbu', 'Edit family relationship'),
      {
        if (asChild)
          'kind': t('Změnit typ rodičovství', 'Change relationship type'),
        if (f.parents.length == 2 || f.hasMarriage)
          'date': t('Datum sňatku', 'Marriage date'),
        'remove': asChild
            ? t('Odebrat dítě z této rodiny', 'Unlink child from this family')
            : t(
                'Odebrat rodiče z této rodiny',
                'Unlink parent from this family',
              ),
      },
    );
    if (action == null || !mounted) return;
    String? value;
    if (action == 'kind') {
      value = await choose(context, t, t('Typ vztahu', 'Relationship type'), {
        for (final k in ['birth', 'adopted', 'foster', 'other']) k: kind(k),
      });
    }
    if (action == 'date' && mounted) {
      await editForm(
        context,
        t,
        t('Sňatek', 'Marriage'),
        [
          Field('date', t('Datum', 'Date'), initial: f.date),
          if (f.datePhrase.isNotEmpty)
            Field(
              'phrase',
              t('Slovní zápis data', 'Original date wording'),
              initial: f.datePhrase,
            ),
        ],
        save: (values) => commit((a) {
          final g = a.families.firstWhere((e) => e.id == fid);
          g.date = values['date']!;
          g.datePhrase = values['phrase'] ?? '';
        }),
      );
      return;
    }
    if (action == 'remove' && mounted) {
      if (!await confirm(
        context,
        t,
        t('Odebrat vazbu?', 'Remove this relationship?'),
        [
          if (f.parents.isEmpty)
            t('Neuvedení rodiče', 'Unnamed parents')
          else
            f.parents.map((s) => data.people[s]!.name).join(' + '),
          if (f.dateLabel.isNotEmpty) f.dateLabel,
          if (asChild)
            '${data.people[id]!.pickerLabel} · ${kind(f.children[id]!)}',
        ].join('\n'),
      )) {
        return;
      }
    }
    if (value == null && action != 'remove') return;
    commit((a) {
      final g = a.families.firstWhere((e) => e.id == fid);
      if (action == 'kind') {
        g.children[id] = value!;
      } else {
        if (asChild) {
          g.children.remove(id);
        } else {
          g.removeParent(id);
        }
        if (g.emptyLink) {
          a.families.remove(g);
        }
      }
    });
  }

  Future<void> editEvent(String id, [Json? old]) async {
    final type =
        old?['type'] ??
        await choose(context, t, t('Druh události', 'Event type'), {
          for (final k in [
            'BIRT',
            'DEAT',
            'RESI',
            'BAPM',
            'BURI',
            'OCCU',
            'EDUC',
            'EMIG',
            'IMMI',
            'EVEN',
          ])
            k: eventLabel(k),
        });
    if (type == null || !mounted) return;
    final hasValue =
        const {'OCCU', 'EDUC', 'RESI', 'EVEN'}.contains(type) ||
        (old?['value'] ?? '') != '';
    var opposite = false;
    await editForm(
      context,
      t,
      eventLabel(type),
      [
        if (hasValue)
          Field(
            'value',
            t('Hodnota', 'Value'),
            initial: old?['value'] ?? '',
            lines: 2,
          ),
        Field(
          'date',
          t('Datum nebo období', 'Date or period'),
          initial: old?['date'] ?? '',
        ),
        Field('place', t('Místo', 'Place'), initial: old?['place'] ?? ''),
        if ((old?['datePhrase'] ?? '') != '')
          Field(
            'datePhrase',
            t('Slovní zápis data', 'Original date wording'),
            initial: old!['datePhrase'],
          ),
        if (type == 'EVEN' || old?.containsKey('classification') == true)
          Field(
            'classification',
            t('Druh nebo označení události', 'Event classification'),
            initial: old?['classification'] ?? '',
          ),
        Field(
          'detail',
          t('Upřesnění', 'Details'),
          initial: old?['detail'] ?? '',
          lines: 3,
        ),
      ],
      confirmSave: (ctx, r) async {
        final denied = isNegatedEvent({'type': type, 'value': r['value']});
        opposite = old != null && isNegatedEvent(old) != denied;
        if (denied) r['value'] = 'N';
        if (!opposite) return true;
        return confirm(
          ctx,
          t,
          t('Změna významu zápisu', 'Change of meaning'),
          t(
            'Nový údaj se uloží zvlášť bez původních citací. Původní zápis a jeho doklady zůstanou zachované.',
            'The new record will be saved separately without the original citations. The original record and evidence will be kept.',
          ),
          action: t('Uložit zvlášť', 'Save separately'),
        );
      },
      save: (r) => commit((a) {
        final events = a.people[id]!.events;
        final e = old == null || opposite
            ? event(type, r['date']!)
            : events.singleWhere((e) => e['id'] == old['id']);
        if (old != null &&
            !old.containsKey('classification') &&
            r['classification'] == '') {
          r.remove('classification');
        }
        e.addAll(r);
        if (old == null || opposite) events.add(e);
      }),
    );
  }

  Future<void> deleteEvent(BuildContext ctx, String pid, Json e) async {
    final summary = [
      eventLabel(e['type']),
      e['value'] ?? '',
      e['date'],
      e['place'],
    ].where((s) => s != '').join(' · ');
    if (!await confirm(
      ctx,
      t,
      t('Odstranit událost?', 'Delete event?'),
      summary,
      action: t('Odstranit', 'Delete'),
    )) {
      return;
    }
    if (!mounted) return;
    commit((a) {
      final events = a.people[pid]!.events;
      events.remove(events.singleWhere((row) => row['id'] == e['id']));
    });
  }

  Future<bool> removePersonMedia(
    BuildContext ctx,
    String pid,
    String mid, {
    bool allowProjectDelete = false,
  }) async {
    final name = mediaById(mid)['name'] as String;
    final personName = data.people[pid]!.name;
    late final warning = deleteMediaWarning(
      data.people.values.where((p) => p.media.contains(mid)).length,
      mediaSources()[mid]?.length ?? 0,
    );
    var deleteFile = false;
    String? error;
    final removed = await showDialog<bool>(
      context: ctx,
      builder: (_) => StatefulBuilder(
        builder: (dialog, refresh) {
          void save() {
            if (!mounted || ModalRoute.isCurrentOf(dialog) != true) return;
            try {
              commit((a) {
                if (deleteFile) {
                  a.deleteMedia(mid);
                } else {
                  a.detachPersonMedia(pid, mid);
                }
              });
              Navigator.pop(dialog, true);
            } on StaleProjectEdit {
              refresh(
                () => error = t(
                  'Projekt se mezitím změnil. Vraťte se na kartu osoby a zkontrolujte přílohy.',
                  'The project changed. Return to the profile and check the attachments.',
                ),
              );
            } catch (e) {
              refresh(
                () =>
                    error = '${t("Uložení se nezdařilo", "Save failed")} · $e',
              );
            }
          }

          return AlertDialog(
            scrollable: true,
            title: Text(
              deleteFile
                  ? t('Smazat soubor z projektu?', 'Delete file from project?')
                  : t('Odebrat z karty osoby?', 'Remove from profile?'),
            ),
            content: SizedBox(
              width: 480,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: Theme.of(dialog).textTheme.titleSmall),
                  if (allowProjectDelete)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(
                        t(
                          'Smazat z celého projektu',
                          'Delete from entire project',
                        ),
                      ),
                      value: deleteFile,
                      onChanged: (value) => refresh(() => deleteFile = value!),
                    )
                  else
                    const SizedBox(height: 12),
                  Text(
                    deleteFile
                        ? warning
                        : t(
                            'Přílohu odeberete jen z karty osoby $personName. V Pramenech a u dalších osob zůstane dostupná.',
                            'This removes the attachment only from the profile of $personName. It stays in Sources and on other linked profiles.',
                          ),
                  ),
                  if (error != null) dialogError(dialog, error!),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: Text(t('Zrušit', 'Cancel')),
              ),
              FilledButton(
                style: deleteFile
                    ? FilledButton.styleFrom(
                        backgroundColor: Theme.of(dialog).colorScheme.error,
                        foregroundColor: Theme.of(dialog).colorScheme.onError,
                      )
                    : null,
                onPressed: save,
                child: Text(
                  deleteFile ? t('Smazat', 'Delete') : t('Odebrat', 'Remove'),
                ),
              ),
            ],
          );
        },
      ),
    );
    return removed ?? false;
  }

  Future<void> linkCitation(String pid, String eid) async {
    final current = strings(
      data.people[pid]!.events.singleWhere((e) => e['id'] == eid)['citations'],
    ).toSet();
    final labels = <String, String>{};
    final counts = <String, int>{};
    for (final c in data.citations) {
      final name = citationName(c);
      labels[c['id']] = name;
      counts[name] = (counts[name] ?? 0) + 1;
    }
    final detailed = <String, int>{};
    for (final c in data.citations) {
      final name = labels[c['id']]!;
      if (counts[name] == 1) continue;
      final label = [
        name,
        for (final key in ['text', 'note', 'url'])
          if ((c[key] ?? '') != '') c[key],
      ].join('\n');
      labels[c['id']] = label;
      detailed[label] = (detailed[label] ?? 0) + 1;
    }
    String option(Json c) {
      final label = labels[c['id']]!;
      return (detailed[label] ?? 0) > 1 ? '$label\nID · ${c['id']}' : label;
    }

    final options = {
      for (final c in data.citations.where((c) => current.contains(c['id'])))
        c['id'] as String: '${t("Odebrat odkaz", "Unlink")} · ${option(c)}',
      for (final c in data.citations.where((c) => !current.contains(c['id'])))
        c['id'] as String: option(c),
    };
    final choice = await choose(
      context,
      t,
      t('Připojit citaci k události', 'Cite this event'),
      options,
      search: true,
    );
    if (choice == null) return;
    commit((a) {
      final e = a.people[pid]!.events.singleWhere((e) => e['id'] == eid);
      final refs = strings(e['citations']);
      if (current.contains(choice)) {
        e['citations'] = refs.where((id) => id != choice).toList();
      } else {
        e['citations'] = {...refs, choice}.toList();
      }
    });
  }

  Future<String?> saveBytes(
    String fileName,
    Uint8List bytes, {
    List<String>? allowedExtensions,
    VoidCallback? beforeWrite,
  }) async {
    // On mobile the picker itself writes the supplied bytes.
    beforeWrite?.call();
    final selected = await FilePicker.platform.saveFile(
      fileName: fileName,
      bytes: _isMobile ? bytes : null,
      type: allowedExtensions == null ? FileType.any : FileType.custom,
      allowedExtensions: allowedExtensions,
    );
    if (selected == null || _isMobile) return selected;
    final dest = desktopExportPath(selected, allowedExtensions);
    await vault.writeExport(File(dest), bytes, beforeWrite: beforeWrite);
    return dest;
  }

  String desktopExportPath(String dest, List<String>? allowedExtensions) {
    if (allowedExtensions != null && allowedExtensions.length == 1) {
      final ext = allowedExtensions.single;
      if (!dest.toLowerCase().endsWith('.$ext') &&
          path.extension(dest).isEmpty &&
          !File('$dest.$ext').existsSync()) {
        dest = '$dest.$ext';
      }
    }
    return dest;
  }

  Future<void> openPersonMedia(String personId, String mediaId) async {
    final ids = data.people[personId]!.media.toSet();
    final byId = {for (final m in data.media) m['id']: m};
    final files = [for (final id in ids) byId[id]!];
    final index = files.indexWhere((file) => file['id'] == mediaId);
    if (index >= 0) {
      await showAttachments(
        files,
        index,
        onDelete: (file) => removePersonMedia(
          context,
          personId,
          file['id'],
          allowProjectDelete: true,
        ),
      );
    }
  }

  Future<void> showAttachments(
    List<Json> files,
    int index, {
    Map<String, Uint8List> pending = const {},
    Future<bool> Function(Json file)? onDelete,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => AttachmentViewer(
        files: files,
        initialIndex: index,
        t: t,
        onDelete: onDelete,
        readBytes: (file) => pending[file['hash']] ?? vault.bytes(file['hash']),
        openDocument: (file) =>
            guard(() => openDocumentRecord(file, pending[file['hash']])),
      ),
    );
  }

  Future<void> openFileRecord(
    Json selected,
    List<Json> files, {
    Map<String, Uint8List> pending = const {},
  }) async {
    final name = selected['name'] as String;
    if (files.length == 1 &&
        !hasImagePreview(name) &&
        !hasPdfPreview(name) &&
        !hasMarkdownPreview(name)) {
      await openDocumentRecord(selected, pending[selected['hash']]);
      return;
    }
    await showAttachments(files, files.indexOf(selected), pending: pending);
  }

  Future<void> openDocumentRecord(Json m, [Uint8List? pending]) async {
    final name = safeName(m['name']),
        hash = m['hash'] as String,
        bytes = pending ?? vault.bytes(hash);
    if (opensInDocumentReader(name)) {
      final temp = await getTemporaryDirectory(),
          previewDir = Directory(path.join(temp.path, 'family-atlas-preview'));
      await previewDir.create(recursive: true);
      final cutoff = DateTime.now().subtract(const Duration(hours: 1));
      try {
        for (final entry in previewDir.listSync().whereType<File>()) {
          if (entry.lastModifiedSync().isBefore(cutoff)) entry.deleteSync();
        }
      } catch (_) {}
      final prefix = hash.length > 12 ? hash.substring(0, 12) : hash;
      final file = File(path.join(previewDir.path, '$prefix-$name'));
      await file.writeAsBytes(bytes);
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) message(result.message);
      return;
    }
    await saveBytes(name, bytes);
  }

  Future<void> copyAgentCard(String id) async {
    final card = agentCard(data, vault.current!, id);
    await Clipboard.setData(
      ClipboardData(text: const JsonEncoder.withIndent('  ').convert(card)),
    );
    if (mounted) {
      message(
        t(
          'Karta včetně rodiny a pramenů zkopírována.',
          'Card with family and sources copied.',
        ),
      );
    }
  }

  Future<void> copyForAi(BuildContext ctx, String id) async {
    final project = vault.current!;
    if (!await confirm(
          ctx,
          t,
          t('Zkopírovat zadání pro AI?', 'Copy prompt for AI?'),
          t(
            'Do systémové schránky se zkopíruje zadání a karta osoby včetně poznámek, údajů o příbuzných, pramenů a názvů příloh. Atlas nic neodesílá.\n\n'
                'Vložte zadání do místního chatu a přidejte doklad. Zkopírujte odpověď a na této kartě zvolte „Vložit návrh změn“. Před uložením návrh zkontrolujte.',
            'The system clipboard will contain a prompt and this person’s card, including notes, family details, sources and attachment names. Atlas sends nothing.\n\n'
                'Paste the prompt into a local chat and add your evidence. Copy the reply and choose “Paste proposed changes” on this card. Review the proposal before saving.',
          ),
          action: t('Zkopírovat', 'Copy'),
        ) ||
        !ctx.mounted ||
        vault.current != project) {
      return;
    }
    final prompt = agentPrompt(agentCard(data, project, id), t);
    await Clipboard.setData(ClipboardData(text: prompt));
    if (mounted) {
      message(t('Zadání pro AI zkopírováno.', 'AI prompt copied.'));
    }
  }

  Future<void> pasteProposal(BuildContext ctx, String id) async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    if (!ctx.mounted) return;
    final text = clipboard?.text;
    if (text == null || text.trim().isEmpty) {
      message(
        t(
          'Nejprve zkopírujte návrh změny ve formátu JSON.',
          'Copy a JSON proposal first.',
        ),
      );
      return;
    }
    final input = parseClipboardProposal(text);
    final project = vault.current!;
    final draft = Atlas.read(jsonDecode(jsonEncode(data.toJson())))
      ..revision = data.revision
      ..projectIdentity = data.projectIdentity;
    final change = prepareProposal(draft, project, input, expectedPerson: id);
    draft.validate();
    final lines = <String>[draft.people[id]!.pickerLabel];
    final finding = change['finding'] as Json?;
    if (finding != null) {
      lines.addAll([
        t('Badatelský deník · K ověření', 'Research log · To verify'),
        finding['title'],
        finding['note'],
      ]);
    } else {
      final e = change['event'] as Json, before = change['before'] as Json?;
      lines.add(eventLabel(e['type']));
      for (final field in {
        'date': t('Datum', 'Date'),
        'datePhrase': t('Původní slovní zápis data', 'Original date wording'),
        'place': t('Místo', 'Place'),
        'value': t('Hodnota', 'Value'),
        'detail': t('Upřesnění', 'Details'),
      }.entries) {
        final old = before?[field.key] ?? '', value = e[field.key] ?? '';
        if (value != '') {
          lines.add(
            '${field.value} · ${old != '' && old != value ? '$old → ' : ''}$value',
          );
        }
      }
      final source = change['source'] as Json,
          citation = change['citation'] as Json;
      lines.addAll([
        '',
        t('Pramen a citace', 'Source and citation'),
        for (final v in [
          sourceLabel(source),
          source['archive'],
          source['ref'],
          citation['page'],
          citation['url'],
          citation['text'],
          citation['note'],
        ])
          if (v is String && v.isNotEmpty) v,
      ]);
    }
    if (!await confirm(
          ctx,
          t,
          t('Náhled změny', 'Review change'),
          lines.join('\n'),
          action: t('Uložit změnu', 'Save change'),
        ) ||
        !ctx.mounted) {
      return;
    }
    if (vault.current != project) return;
    vault.save(draft);
    redraw(() => data = draft);
    message(t('Změna uložena.', 'Change saved.'));
  }

  Future<void> profile(String id) async {
    final desktop = MediaQuery.sizeOf(context).width >= 830;
    Widget cardAction(String label, IconData icon, VoidCallback run) => desktop
        ? TextButton.icon(
            icon: Icon(icon, size: 17),
            label: Text(label),
            onPressed: run,
          )
        : IconButton(tooltip: label, icon: Icon(icon), onPressed: run);
    Widget content(BuildContext ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final p = data.people[id];
        if (p == null) {
          return AlertDialog(
            content: Text(
              t(
                'Osoba byla mezitím odstraněna.',
                'This person has been deleted.',
              ),
            ),
            actions: [
              IconButton(
                tooltip: t('Zavřít', 'Close'),
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close),
              ),
            ],
          );
        }
        Future<void> act(Future<void> Function() task) async {
          await guard(task);
          if (ctx.mounted) refresh(() {});
        }

        final families = data.families
            .where((f) => f.parents.contains(id) || f.children.containsKey(id))
            .toList();
        final asParent = families.where((f) => f.parents.contains(id));
        final relatives = {
          t('Rodiče', 'Parents'): {
            for (final f in families)
              if (f.children.containsKey(id)) ...f.parents,
          },
          t('Partner / partnerka', 'Partner'): {
            for (final f in asParent) ...f.parents.where((pid) => pid != id),
          },
          t('Sourozenci', 'Siblings'): data.siblingsOf(id),
          t('Děti', 'Children'): {for (final f in asParent) ...f.children.keys},
        };
        final mediaIds = p.media.toSet();
        return FractionallySizedBox(
          heightFactor: desktop ? 1 : .88,
          child: ScaffoldMessenger(
            key: sheetMessenger,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
                children: [
                  Row(
                    children: [
                      PersonAvatar(p, t, radius: 25),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: const TextStyle(
                                fontSize: 24,
                                fontFamily: 'AtlasSerif',
                              ),
                            ),
                            Text(
                              '${p.years}${p.maiden.isEmpty ? '' : ' · ${t("roz.", "born")} ${p.maiden}'}',
                            ),
                            if (p.birthPlace.isNotEmpty)
                              Text(
                                '${t("Místo narození", "Place of birth")} · ${p.birthPlace}',
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: t('Upravit', 'Edit'),
                        onPressed: () => act(() => editPerson(p)),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: t('Zavřít', 'Close'),
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      cardAction(
                        t('Kopírovat kartu', 'Copy card'),
                        Icons.copy,
                        () => act(() => copyAgentCard(id)),
                      ),
                      cardAction(
                        t('Kopírovat pro AI', 'Copy for AI'),
                        Icons.auto_awesome_outlined,
                        () => act(() => copyForAi(ctx, id)),
                      ),
                      cardAction(
                        t('Vložit návrh změn', 'Paste proposed changes'),
                        Icons.content_paste,
                        () => act(() => pasteProposal(ctx, id)),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(ctx).colorScheme.error,
                        ),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(t('Odstranit osobu', 'Delete person')),
                        onPressed: () => act(() async {
                          if (await deletePerson(ctx, p) && ctx.mounted) {
                            Navigator.pop(ctx);
                          }
                        }),
                      ),
                    ],
                  ),
                  if (p.note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: SelectableText(p.note),
                    ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.family_restroom, size: 17),
                        label: Text(t('Propojit rodinu', 'Link a family')),
                        onPressed: data.people.length > 1
                            ? () => act(() => linkFamily(id))
                            : null,
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.route_outlined, size: 17),
                        label: Text(
                          t('Příbuzenská cesta', 'Relationship path'),
                        ),
                        onPressed: data.people.length > 1
                            ? () => act(() => relatePath(id))
                            : null,
                      ),
                      for (final e in {
                        'parent': t('Přidat rodiče', 'Add parent'),
                        'partner': t('Přidat partnera', 'Add partner'),
                        'child': t('Přidat dítě', 'Add child'),
                      }.entries)
                        ActionChip(
                          avatar: const Icon(Icons.add, size: 15),
                          label: Text(e.value),
                          onPressed: () => act(() => relation(id, e.key)),
                        ),
                    ],
                  ),
                  section(t('Rodina', 'Family')),
                  for (final entry in relatives.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: MergeSemantics(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 2,
                              child: Text(
                                entry.key,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 3,
                              child: Text(
                                entry.value.isEmpty
                                    ? t('Neuvedeno', 'Not recorded')
                                    : entry.value
                                          .map((pid) => data.people[pid]!.name)
                                          .join('\n'),
                                style: entry.value.isEmpty
                                    ? TextStyle(
                                        color: Theme.of(ctx)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (families.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: Text(
                        t(
                          'Podrobnosti a úpravy vazeb',
                          'Relationship details and editing',
                        ),
                      ),
                      children: [
                        for (final f in families)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.account_tree_outlined),
                            title: Text(
                              f.parents.isEmpty
                                  ? (f.siblingGroup
                                        ? t('Sourozenci', 'Siblings')
                                        : t(
                                            'Neuvedení rodiče',
                                            'Unnamed parents',
                                          ))
                                  : f.parents
                                        .map((pid) => data.people[pid]!.name)
                                        .join(' + '),
                            ),
                            subtitle: Text(
                              [
                                if (f.dateLabel.isNotEmpty) f.dateLabel,
                                if (f.marriageAffirmed && f.dateLabel.isEmpty)
                                  t(
                                    'Sňatek doložen, datum neuvedeno',
                                    'Marriage confirmed, date unknown',
                                  ),
                                if (f.parents.isEmpty)
                                  f.children.keys
                                      .where((pid) => pid != id)
                                      .map((pid) => data.people[pid]!.name)
                                      .join(', ')
                                else if (f.children.isNotEmpty)
                                  '${t("Děti", "Children")} · ${f.children.keys.map((pid) => data.people[pid]!.name).join(", ")}',
                                if (!f.siblingGroup && f.children[id] != null)
                                  kind(f.children[id]!),
                              ].join('\n'),
                            ),
                            trailing: IconButton(
                              tooltip: t('Upravit vazbu', 'Edit relationship'),
                              onPressed: () =>
                                  act(() => changeFamily(f.id, id)),
                              icon: const Icon(Icons.tune),
                            ),
                          ),
                      ],
                    ),
                  section(
                    t('Životní události', 'Life events'),
                    add: () => act(() => editEvent(id)),
                  ),
                  for (final e in p.events)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.timeline),
                      title: Text(
                        [
                          eventLabel(e['type']),
                          e['value'] ?? '',
                          displayDate(e['date'], e['datePhrase']),
                        ].where((s) => s != '').join(' · '),
                      ),
                      subtitle: Text(
                        [
                          e['place'],
                          e['classification'] ?? '',
                          e['detail'] ?? '',
                          for (final c in data.citations.where(
                            (c) => strings(e['citations']).contains(c['id']),
                          ))
                            citationName(c),
                        ].where((s) => s != '').join('\n'),
                      ),
                      onTap: () => act(() => editEvent(id, e)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: t('Připojit citaci', 'Link citation'),
                            icon: const Icon(Icons.bookmark_add_outlined),
                            onPressed: () =>
                                act(() => linkCitation(id, e['id'])),
                          ),
                          IconButton(
                            tooltip: t('Odstranit událost', 'Delete event'),
                            color: Theme.of(ctx).colorScheme.error,
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => act(() => deleteEvent(ctx, id, e)),
                          ),
                        ],
                      ),
                    ),
                  section(t('Fotografie a dokumenty', 'Photos and documents')),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => act(() => uploadMedia(person: id)),
                        icon: const Icon(Icons.upload_file),
                        label: Text(t('Nahrát soubor', 'Upload file')),
                      ),
                      if (data.media.any((m) => !mediaIds.contains(m['id'])))
                        OutlinedButton.icon(
                          onPressed: () => act(
                            () => chooseExistingMedia(mediaIds, person: id),
                          ),
                          icon: const Icon(Icons.folder_open_outlined),
                          label: Text(
                            t('Vybrat z Pramenů', 'Choose from Sources'),
                          ),
                        ),
                      if (_isMobile)
                        OutlinedButton.icon(
                          onPressed: () =>
                              act(() => uploadMedia(person: id, camera: true)),
                          icon: const Icon(Icons.photo_camera_outlined),
                          label: Text(t('Vyfotit', 'Take a photo')),
                        ),
                    ],
                  ),
                  for (final mid in mediaIds)
                    mediaTile(
                      mediaById(mid),
                      act,
                      open: () => openPersonMedia(id, mid),
                      person: id,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
    Widget liveContent(BuildContext ctx) => ValueListenableBuilder<int>(
      valueListenable: externalUpdates,
      builder: (ctx, _, _) => content(ctx),
    );
    if (desktop) {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: t('Zavřít', 'Close'),
        pageBuilder: (ctx, _, _) => Align(
          alignment: Alignment.centerRight,
          child: Material(
            color: Theme.of(ctx).colorScheme.surface,
            child: SafeArea(
              child: SizedBox(
                width: (MediaQuery.sizeOf(ctx).width / 2).clamp(540.0, 640.0),
                child: liveContent(ctx),
              ),
            ),
          ),
        ),
      );
    } else {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: liveContent,
      );
    }
  }
}
