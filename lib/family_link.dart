part of 'main.dart';

class _FamilyLinkDialog extends StatefulWidget {
  const _FamilyLinkDialog(
    this.atlas,
    this.t,
    this.initialParent,
    this.initialPartner,
    this.initialChildren,
    this.onSave,
  );
  final Atlas atlas;
  final Tr t;
  final String? initialParent, initialPartner;
  final Set<String> initialChildren;
  final Future<bool> Function(
    Set<String>,
    Set<String>,
    String,
    String?,
    String?,
  )
  onSave;

  @override
  State<_FamilyLinkDialog> createState() => _FamilyLinkDialogState();
}

class _FamilyLinkDialogState extends State<_FamilyLinkDialog> {
  late final people = widget.atlas.people.values.toList()
    ..sort((a, b) => fold(a.name).compareTo(fold(b.name)));
  String? parent, partner, error, familyId;
  bool saving = false;
  final selected = <String>{};
  // Keep the focused child search and scroll position when the keyboard
  // changes the space available for the dialog heading.
  final _contentKey = GlobalKey();
  String filter = '', kind = 'birth';
  final date = TextEditingController(),
      searchController = TextEditingController();
  Tr get t => widget.t;
  Set<String> get parents => {?parent, ?partner};
  Family? get family =>
      widget.atlas.families.where((f) => f.id == familyId).firstOrNull;

  @override
  void initState() {
    super.initState();
    selected.addAll(widget.initialChildren);
    setParent(widget.initialParent);
    if (widget.initialPartner != null) setPartner(widget.initialPartner);
  }

  void setParent(String? id) {
    parent = id;
    final partners = {
      for (final f in widget.atlas.families)
        if (f.parents.length == 2 && f.parents.contains(id))
          ...f.parents.where((p) => p != id),
    };
    setPartner(
      partners.length == 1 && !selected.contains(partners.single)
          ? partners.single
          : null,
    );
  }

  void setPartner(String? id) {
    partner = id;
    selected.removeAll(parents);
    final matches = widget.atlas.familiesWithParents(parents);
    final single = matches.singleOrNull;
    setFamily(
      parent == null
          ? null
          : partner != null
          ? single?.id
          : single != null && !single.hasMarriage && !single.separateParentage
          ? single.id
          : null,
    );
  }

  String familyLabel(Family f, int index) => [
    '${t("Rodina", "Family")} ${index + 1}',
    if (f.dateLabel.isNotEmpty)
      f.dateLabel
    else if (f.marriageAffirmed)
      t('Doložený sňatek', 'Confirmed marriage'),
    if (f.separateParentage) t('Oddělené vazby', 'Separate links'),
  ].join(' · ');

  Future<void> pickSingleFamily(List<Family> matches) async {
    final choice = await choose(context, t, t('Rodina', 'Family'), {
      '': t('Samostatná rodičovská vazba', 'Separate parent family'),
      for (final (i, f) in matches.indexed) f.id: familyLabel(f, i),
    });
    if (!mounted || choice == null) return;
    setState(() => setFamily(choice.isEmpty ? null : choice));
  }

  static String _initialMarriage(Family? f) =>
      f == null ? '' : (f.date.isNotEmpty ? f.date : f.datePhrase);

  void setFamily(String? id) {
    familyId = id;
    date.text = _initialMarriage(family);
    error = null;
  }

  @override
  void dispose() {
    date.dispose();
    searchController.dispose();
    super.dispose();
  }

  Future<void> pickParent(bool second) async {
    final choice = await choose(
      context,
      t,
      second
          ? t('Vybrat partnera či partnerku', 'Choose a partner')
          : t('Vybrat rodiče', 'Choose a parent'),
      {
        for (final p in people)
          if (!widget.initialChildren.contains(p.id) &&
              (!second || p.id != parent))
            p.id: p.pickerLabel,
      },
      search: true,
    );
    if (choice == null || !mounted) return;
    setState(() => second ? setPartner(choice) : setParent(choice));
  }

  Widget member(String label, String? id, {bool second = false}) {
    final p = widget.atlas.people[id];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(second ? Icons.favorite_border : Icons.person_outline),
      title: Text(p?.name ?? label),
      subtitle: p == null ? null : Text('$label · ${p.years}'),
      trailing: const Icon(Icons.expand_more),
      onTap: !second || parent != null ? () => pickParent(second) : null,
    );
  }

  Future<void> save() async {
    final route = ModalRoute.of(context);
    if (saving || route?.isCurrent != true) return;
    saving = true;
    try {
      final applied = await widget.onSave(
        parents,
        selected,
        kind,
        partner == null ? null : date.text.trim(),
        familyId,
      );
      if (applied && mounted && route!.isCurrent) Navigator.pop(context, true);
    } on FamilyLinkConflict catch (e) {
      if (!mounted) return;
      final name = widget.atlas.people[e.child]!.name;
      final reason = switch (e.issue) {
        FamilyLinkIssue.cycle => t(
          'Toto dítě je předkem vybraného rodiče.',
          'This child is an ancestor of a selected parent.',
        ),
        FamilyLinkIssue.overlappingParents => t(
          'Vazba k tomuto rodiči už patří do jiné rodiny. Zkontrolujte ji na kartě osoby.',
          'This child is already linked to this parent in another family. Check the relationship on the person’s profile.',
        ),
        FamilyLinkIssue.conflictingKinds => t(
          'U rodičů jsou evidovány různé typy rodičovství. Zkontrolujte je na kartě osoby.',
          'The existing parents have different relationship types. Check them on the person’s profile.',
        ),
        FamilyLinkIssue.incompatibleRoles => t(
          'Partner nemůže být zároveň rodičem, dítětem ani sourozencem téže osoby.',
          'A partner cannot also be a parent, child or sibling of the same person.',
        ),
      };
      setState(() => error = '$name · $reason');
    } on StaleProjectEdit {
      if (!mounted) return;
      setState(
        () => error = t(
          'Projekt se mezitím změnil. Zkontrolujte vazby na aktualizované kartě.',
          'The project changed. Check the relationships on the updated profile.',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(
        () => error = '${t("Uložení se nezdařilo", "Could not save")} · $e',
      );
    } finally {
      saving = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = family;
    final matches = widget.atlas.familiesWithParents(parents).toList();
    final needsUnion =
        partner != null && matches.length > 1 && existing == null;
    final newChildren = selected
        .where((id) => existing?.children.containsKey(id) != true)
        .length;
    final parentIds = parents;
    final candidates = people.where((p) => !parentIds.contains(p.id)).toList();
    final showFilter = candidates.length > 8;
    final visible = candidates
        .where((p) => !showFilter || fold(p.pickerLabel).contains(filter))
        .toList();
    final canSave =
        parent != null &&
        !needsUnion &&
        (newChildren > 0 ||
            partner != null &&
                (existing == null ||
                    date.text.trim() != _initialMarriage(existing)));
    final short = shortDialog(context);
    return AlertDialog(
      key: ValueKey(short),
      insetPadding: short
          ? const EdgeInsets.all(4)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      contentPadding: short ? const EdgeInsets.all(8) : null,
      actionsPadding: short ? const EdgeInsets.symmetric(horizontal: 8) : null,
      title: short ? null : Text(t('Propojit rodinu', 'Link a family')),
      content: SizedBox(
        key: _contentKey,
        width: 460,
        height: parent == null ? 145 : 500,
        child: ListView.builder(
          itemCount:
              1 +
              (parent == null
                  ? 0
                  : visible.length + (candidates.isEmpty ? 0 : 1)),
          itemBuilder: (context, index) {
            if (parent != null &&
                candidates.isNotEmpty &&
                index == visible.length + 1) {
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: kind,
                  decoration: InputDecoration(
                    labelText: t('Typ nových vazeb', 'New child relationships'),
                  ),
                  items: [
                    for (final entry in {
                      'birth': t('Biologické', 'Biological'),
                      'adopted': t('Osvojení', 'Adoptive'),
                      'foster': t('Pěstounství', 'Foster'),
                      'other': t('Jiné', 'Other'),
                    }.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => kind = value);
                  },
                ),
              );
            }
            if (index > 0) {
              final child = visible[index - 1];
              final linked = existing?.children.containsKey(child.id) == true;
              return CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(child.name),
                subtitle: Text(
                  linked
                      ? t('Už v této rodině', 'Already in this family')
                      : child.years,
                ),
                value: linked || selected.contains(child.id),
                onChanged: linked
                    ? null
                    : (checked) => setState(() {
                        if (checked == true) {
                          selected.add(child.id);
                        } else {
                          selected.remove(child.id);
                        }
                        error = null;
                      }),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                member(t('Rodič', 'Parent'), parent),
                Row(
                  children: [
                    Expanded(
                      child: member(
                        t('Partner / partnerka', 'Partner'),
                        partner,
                        second: true,
                      ),
                    ),
                    if (partner != null)
                      IconButton(
                        tooltip: t(
                          'Použít jen jednoho rodiče',
                          'Use one parent only',
                        ),
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => setPartner(null)),
                      ),
                  ],
                ),
                if (parent != null &&
                    partner == null &&
                    (matches.length > 1 ||
                        matches.any(
                          (f) => f.hasMarriage || f.separateParentage,
                        )))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.family_restroom),
                    title: Text(
                      existing == null
                          ? t(
                              'Samostatná rodičovská vazba',
                              'Separate parent family',
                            )
                          : familyLabel(existing, matches.indexOf(existing)),
                    ),
                    subtitle: Text(
                      t('Vybrat konkrétní rodinu', 'Choose a specific family'),
                    ),
                    trailing: const Icon(Icons.expand_more),
                    onTap: () => pickSingleFamily(matches),
                  ),
                if (partner != null && matches.length > 1)
                  DropdownButtonFormField<String>(
                    key: ValueKey(familyId),
                    isExpanded: true,
                    initialValue: familyId,
                    decoration: InputDecoration(
                      labelText: t('Rodina', 'Family'),
                      hintText: t('Vyberte svazek rodičů', 'Select a union'),
                    ),
                    items: [
                      for (final (i, f) in matches.indexed)
                        DropdownMenuItem(
                          value: f.id,
                          child: Text(
                            familyLabel(f, i),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (id) => setState(() => setFamily(id)),
                  ),
                if (partner != null && !needsUnion)
                  TextField(
                    controller: date,
                    decoration: InputDecoration(
                      labelText: t(
                        'Datum sňatku (nepovinné)',
                        'Marriage date (optional)',
                      ),
                    ),
                    onChanged: (_) => setState(() => error = null),
                  ),
                if (parent != null) ...[
                  const Divider(height: 28),
                  Text(
                    t('Děti', 'Children'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    partner == null
                        ? t(
                            'Vyberte děti tohoto rodiče.',
                            'Select the children of this parent.',
                          )
                        : t(
                            'Vyberte společné děti obou rodičů.',
                            'Select the children of both parents.',
                          ),
                  ),
                  if (showFilter)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextField(
                        controller: searchController,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          labelText: t('Hledat dítě', 'Find a child'),
                        ),
                        onChanged: (value) =>
                            setState(() => filter = fold(value.trim())),
                      ),
                    ),
                  if (showFilter && visible.isEmpty)
                    Text(t('Žádná odpovídající osoba.', 'No matching person.')),
                ],
              ],
            );
          },
        ),
      ),
      actions: [
        if (error != null) dialogError(context, error!),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(t('Zrušit', 'Cancel')),
        ),
        FilledButton(
          onPressed: canSave ? save : null,
          child: Text(
            newChildren == 0
                ? t('Uložit', 'Save')
                : t(
                    'Uložit (děti: $newChildren)',
                    'Save (children: $newChildren)',
                  ),
          ),
        ),
      ],
    );
  }
}
