part of 'main.dart';

class _NewPersonFamily {
  _NewPersonFamily({
    this.lockedParent,
    this.lockedSibling,
    this.forChild,
    this.forPartner,
  }) : siblings = {?lockedSibling};
  final String? lockedParent, lockedSibling, forChild, forPartner;
  final parents = <Person>[];
  final Set<String> siblings;
  String? selectedFamilyId;

  String? issue(Atlas data, Tr t) {
    final ids = parents.map((p) => p.id).toSet();
    if (ids.length == 2) {
      final matches = data.familiesWithParents(ids);
      if (matches.length > 1 && !matches.any((f) => f.id == selectedFamilyId)) {
        return t(
          'Vyberte svazek rodičů v části Rodiče a sourozenci.',
          'Choose a union under Parents and siblings.',
        );
      }
    }
    if (forChild != null) {
      for (final parent in parents) {
        if (parent.id == forChild || data.wouldCycle(parent.id, forChild!)) {
          return t(
            'Vybraný rodič je potomkem zakládané osoby.',
            'A selected parent is a descendant of this person.',
          );
        }
      }
      for (final sibling in siblings) {
        if (sibling == forChild) {
          return t(
            'Dítě nemůže být zároveň sourozencem svého rodiče.',
            'A child cannot also be a sibling of their own parent.',
          );
        }
      }
    }
    for (final sibling in siblings) {
      for (final parent in parents) {
        if (parent.id == sibling || data.wouldCycle(parent.id, sibling)) {
          return t(
            'Zvolený sourozenec je rodičem nebo předkem vybraného rodiče.',
            'A selected sibling is a parent or ancestor of a selected parent.',
          );
        }
      }
    }
    return null;
  }

  void save(
    Atlas data,
    Person person, {
    String kind = 'birth',
    bool createFamily = false,
    bool separateParentage = false,
  }) {
    data.people[person.id] = person;
    for (final p in parents) {
      data.people.putIfAbsent(p.id, () => p);
    }
    final parentIds = parents.map((p) => p.id).toSet();
    final sharedChildren = {person.id};
    for (final sibling in siblings) {
      // An adoption or marriage can be documented even if the parents
      // are unnamed. A new sibling alone does not identify those parents.
      final known = data.families.where(
        (f) => !f.siblingGroup && f.children.containsKey(sibling),
      );
      if (known.any((f) => f.parents.any(parentIds.contains))) continue;
      // A new sibling's parents do not supply missing parents on the
      // profile from which the user opened the form.
      if (parentIds.isNotEmpty && known.isEmpty && sibling != lockedSibling) {
        sharedChildren.add(sibling);
      } else {
        // A sibling link alone does not identify which parent is shared.
        data.families.add(
          Family(
            newId(),
            [],
            children: {person.id: 'unknown', sibling: 'unknown'},
          ),
        );
      }
    }
    if (parentIds.isNotEmpty) {
      var selected = data.families
          .where((f) => f.id == selectedFamilyId)
          .firstOrNull;
      if (selected != null &&
          (selected.parents.length != parentIds.length ||
              !parentIds.containsAll(selected.parents))) {
        selected = null;
      }
      if (createFamily && selected == null && parentIds.length == 1) {
        selected = Family(newId(), parentIds.toList());
        data.families.add(selected);
      }
      data.connectFamily(
        parentIds,
        sharedChildren,
        kind,
        targetFamily: selected,
        separateParentage: separateParentage,
      );
    }
  }
}

class _FamilyFields extends StatefulWidget {
  const _FamilyFields(this.data, this.draft, this.t, this.createParent);
  final Atlas data;
  final _NewPersonFamily draft;
  final Tr t;
  final Future<Person?> Function() createParent;

  @override
  State<_FamilyFields> createState() => _FamilyFieldsState();
}

class _FamilyFieldsState extends State<_FamilyFields> {
  Tr get t => widget.t;
  _NewPersonFamily get draft => widget.draft;

  Future<void> pick(bool parent) async {
    final newParent = newId();
    final excluded = {
      for (final p in draft.parents) p.id,
      ...draft.siblings,
      ?draft.forChild,
      ?draft.forPartner,
    };
    final people =
        widget.data.people.values
            .where((p) => !excluded.contains(p.id))
            .toList()
          ..sort((a, b) => fold(a.name).compareTo(fold(b.name)));
    final id = await choose(
      context,
      t,
      parent
          ? t('Vybrat rodiče', 'Choose a parent')
          : t('Vybrat sourozence', 'Choose a sibling'),
      {
        if (parent)
          newParent: t('＋ Zadat nového rodiče', '＋ Enter a new parent'),
        for (final p in people) p.id: p.pickerLabel,
      },
      search: true,
    );
    if (!mounted || id == null) return;
    if (!parent) {
      setState(() => draft.siblings.add(id));
      return;
    }
    final p = id == newParent
        ? await widget.createParent()
        : widget.data.people[id];
    if (mounted && p != null) {
      setState(() {
        draft.selectedFamilyId = null;
        draft.parents.add(p);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final parentIds = draft.parents.map((p) => p.id).toSet();
    final matches = widget.data.familiesWithParents(parentIds).toList();
    final suggestions = widget.data.families.where(
      (f) =>
          draft.siblings.isNotEmpty &&
          f.parents.isNotEmpty &&
          !f.parents.contains(draft.forChild) &&
          !f.parents.contains(draft.forPartner) &&
          f.parents.length <= 2 &&
          draft.siblings.every(f.children.containsKey) &&
          parentIds.every(f.parents.contains) &&
          f.parents.any((p) => !parentIds.contains(p)) &&
          !f.parents.any(draft.siblings.contains),
    );
    return ExpansionTile(
      initiallyExpanded:
          draft.parents.isNotEmpty || draft.lockedSibling != null,
      tilePadding: EdgeInsets.zero,
      title: Text(t('Rodiče a sourozenci', 'Parents and siblings')),
      subtitle: draft.parents.isEmpty && draft.siblings.isEmpty
          ? null
          : Text(
              [
                ...draft.parents.map((p) => p.name),
                ...draft.siblings.map((id) => widget.data.people[id]!.name),
              ].join(', '),
            ),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final p in draft.parents)
                InputChip(
                  label: Text(p.name),
                  avatar: const Icon(Icons.person_outline, size: 16),
                  onDeleted: p.id == draft.lockedParent
                      ? null
                      : () => setState(() {
                          draft.selectedFamilyId = null;
                          draft.parents.remove(p);
                        }),
                ),
              if (draft.parents.length < 2)
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(t('Přidat rodiče', 'Add parent')),
                  onPressed: () => pick(true),
                ),
            ],
          ),
        ),
        if (parentIds.length == 2 && matches.length > 1)
          DropdownButtonFormField<String>(
            key: ValueKey((parentIds.first, parentIds.last)),
            isExpanded: true,
            initialValue: matches.any((f) => f.id == draft.selectedFamilyId)
                ? draft.selectedFamilyId
                : null,
            decoration: InputDecoration(
              labelText: t('Svazek rodičů', 'Parents’ union'),
            ),
            items: [
              for (final (i, f) in matches.indexed)
                DropdownMenuItem(
                  value: f.id,
                  child: Text(
                    [
                      '${t("Rodina", "Family")} ${i + 1}',
                      if (f.dateLabel.isNotEmpty) f.dateLabel,
                    ].join(' · '),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) => setState(() => draft.selectedFamilyId = id),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final id in draft.siblings)
                InputChip(
                  label: Text(widget.data.people[id]!.name),
                  avatar: const Icon(Icons.people_outline, size: 16),
                  onDeleted: id == draft.lockedSibling
                      ? null
                      : () => setState(() => draft.siblings.remove(id)),
                ),
              if (widget.data.people.keys.any(
                (id) =>
                    !draft.siblings.contains(id) &&
                    !parentIds.contains(id) &&
                    id != draft.forChild &&
                    id != draft.forPartner,
              ))
                ActionChip(
                  avatar: const Icon(Icons.add, size: 16),
                  label: Text(t('Přidat sourozence', 'Add sibling')),
                  onPressed: () => pick(false),
                ),
            ],
          ),
        ),
        for (final (i, f) in suggestions.indexed)
          TextButton(
            onPressed: () => setState(() {
              draft.selectedFamilyId = f.id;
              draft.parents.addAll(
                f.parents
                    .where((id) => !parentIds.contains(id))
                    .map((id) => widget.data.people[id]!),
              );
            }),
            child: Text(
              [
                t('Převzít rodiče sourozenců', 'Use siblings’ parents'),
                f.parents.map((id) => widget.data.people[id]!.name).join(' + '),
                if (f.dateLabel.isNotEmpty) f.dateLabel,
                if (suggestions.length > 1) '${t("Rodina", "Family")} ${i + 1}',
              ].join(' · '),
            ),
          ),
      ],
    );
  }
}
