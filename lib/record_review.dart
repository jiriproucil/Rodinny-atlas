part of 'main.dart';

class _RecordReview extends StatefulWidget {
  const _RecordReview({
    required this.atlas,
    required this.scan,
    required this.file,
    required this.en,
    required this.t,
    required this.preview,
    required this.save,
    required this.eventLabel,
    required this.sourceLabel,
  });
  final Atlas atlas;
  final ScanResult scan;
  final Json file;
  final bool en;
  final Tr t;
  final Future<void> Function() preview;
  final void Function(RecordDraft) save;
  final String Function(String) eventLabel;
  final String Function(Json) sourceLabel;
  @override
  State<_RecordReview> createState() => _RecordReviewState();
}

class _RecordReviewState extends State<_RecordReview> {
  Tr get t => widget.t;
  ScanResult get scan => widget.scan;
  Atlas get atlas => widget.atlas;
  ColorScheme get colors => Theme.of(context).colorScheme;
  TextTheme get fonts => Theme.of(context).textTheme;
  late final people = {for (final p in scan.people) p.id: p};
  final matches = <String, List<RecordMatch>>{};
  late String title;
  String? sourceId;
  @override
  void initState() {
    super.initState();
    final fileId = widget.file['id'];
    sourceId = <String>{
      for (final s in atlas.sources)
        if (strings(s['media']).contains(fileId)) s['id'] as String,
      for (final c in atlas.citations)
        if (strings(c['media']).contains(fileId)) c['source'] as String,
    }.singleOrNull;
    title = path.basenameWithoutExtension(widget.file['name']);
  }

  String label(ScanPerson p) => recordPersonName(p, widget.en);

  String get sourceName => sourceId == null
      ? title
      : widget.sourceLabel(
          atlas.sources.firstWhere((s) => s['id'] == sourceId),
        );
  Map<String, String> get sexes => {
    'U': t('Neuvedeno', 'Unknown'),
    'M': t('Muž', 'Male'),
    'F': t('Žena', 'Female'),
    'X': t('Jiné', 'Other'),
  };
  Map<String, String> get relations => {
    'parent': t('Rodič a dítě', 'Parent and child'),
    'spouse': t('Sňatek', 'Marriage'),
    'partner': t('Partnerství', 'Partnership'),
    'sibling': t('Sourozenci', 'Siblings'),
  };

  Future<void> chooseSource() async {
    final id = await choose(context, t, t('Vybrat pramen', 'Choose source'), {
      for (final s in atlas.sources) s['id'] as String: widget.sourceLabel(s),
    }, search: true);
    if (id != null && mounted) setState(() => sourceId = id);
  }

  Future<void> newSource() async {
    final r = await editForm(context, t, t('Nový pramen', 'New source'), [
      Field(
        'title',
        t('Název pramene', 'Source title'),
        initial: title,
        required: true,
      ),
    ], action: t('Použít', 'Use'));
    if (r != null && mounted) {
      setState(() {
        sourceId = null;
        title = r['title']!;
      });
    }
  }

  void setTarget(ScanPerson p, {String? id, bool include = true}) {
    setState(() {
      if (!include || id != p.targetId) {
        for (final l in scan.links.where(
          (l) => l.from == p.id || l.to == p.id,
        )) {
          l.include = false;
        }
        p.includeDetails = true;
      }
      p.targetId = id;
      p.include = include;
    });
  }

  Future<void> pick(ScanPerson p) async {
    final id = await choose(
      context,
      t,
      t('Najít osobu v rodokmenu', 'Find a person in the tree'),
      {for (final q in atlas.people.values) q.id: q.pickerLabel},
      search: true,
    );
    if (id != null && mounted) setTarget(p, id: id);
  }

  List<Field> evidenceFields(String page, String text) => [
    Field('page', t('Strana nebo snímek', 'Page or frame'), initial: page),
    Field(
      'evidence',
      t('Úryvek z dokladu', 'Excerpt from the document'),
      initial: text,
      lines: 2,
    ),
  ];

  Future<void> editPerson(ScanPerson p) async {
    final r = await editForm(
      context,
      t,
      t('Upravit přečtené údaje', 'Edit extracted details'),
      [
        Field('given', t('Jméno', 'Given name'), initial: p.given),
        Field('surname', t('Příjmení', 'Surname'), initial: p.surname),
        Field(
          'maiden',
          t('Rodné příjmení', 'Birth surname'),
          initial: p.maiden,
        ),
        Field('sex', t('Pohlaví', 'Sex'), initial: p.sex, choices: sexes),
        ...evidenceFields(p.page, p.evidence),
      ],
      action: t('Použít', 'Use'),
    );
    if (r == null || !mounted) return;
    setState(() {
      p.given = r['given']!;
      p.surname = r['surname']!;
      p.maiden = r['maiden']!;
      p.sex = r['sex']!;
      p.page = r['page']!;
      p.evidence = r['evidence']!;
      matches.remove(p.id);
    });
  }

  Future<void> editEvent(ScanPerson p, ScanEvent e) async {
    final r = await editForm(context, t, t('Upravit událost', 'Edit event'), [
      Field(
        'type',
        t('Událost', 'Event'),
        initial: e.type,
        choices: {
          for (final key in scanEventTypes) key: widget.eventLabel(key),
        },
      ),
      Field('date', t('Datum', 'Date'), initial: e.date),
      Field('place', t('Místo', 'Place'), initial: e.place),
      Field('value', t('Údaj', 'Value'), initial: e.value),
      Field('detail', t('Podrobnosti', 'Details'), initial: e.detail, lines: 3),
      ...evidenceFields(e.page, e.evidence),
    ], action: t('Použít', 'Use'));
    if (r == null || !mounted) return;
    setState(() {
      e.type = r['type']!;
      e.date = r['date']!;
      e.place = r['place']!;
      e.value = r['value']!;
      e.detail = r['detail']!;
      e.page = r['page']!;
      e.evidence = r['evidence']!;
      matches.remove(p.id);
    });
  }

  Future<void> editLink(ScanLink link, String a, String b) async {
    final r = await editForm(
      context,
      t,
      t('Upravit vazbu', 'Edit relationship'),
      [
        Field(
          'kind',
          t('Vazba', 'Relationship'),
          initial: link.kind,
          choices: {
            'parent': t('Rodič · $a', 'Parent · $a'),
            'reverse': t('Rodič · $b', 'Parent · $b'),
            for (final e in relations.entries)
              if (e.key != 'parent') e.key: e.value,
          },
        ),
        Field('date', t('Datum sňatku', 'Marriage date'), initial: link.date),
        ...evidenceFields(link.page, link.evidence),
      ],
      description: '$a · $b',
      validate: (r) => r['kind'] != 'spouse' && r['date']!.isNotEmpty
          ? t(
              'Datum lze uvést jen u sňatku.',
              'A date can only be used for a marriage.',
            )
          : null,
      action: t('Použít', 'Use'),
    );
    if (r != null && mounted) {
      setState(() {
        final reverse = r['kind'] == 'reverse';
        if (reverse) {
          final first = link.from;
          link.from = link.to;
          link.to = first;
        }
        link.kind = reverse ? 'parent' : r['kind']!;
        link.page = r['page']!;
        link.evidence = r['evidence']!;
        link.date = r['date']!;
      });
    }
  }

  Widget notice(String value, {bool warning = false}) {
    final fg = warning ? colors.onErrorContainer : colors.onSecondaryContainer;
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: warning ? colors.errorContainer : colors.secondaryContainer,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning ? Icons.warning_amber_rounded : Icons.info_outline,
            size: 19,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(value, style: TextStyle(color: fg)),
          ),
        ],
      ),
    );
  }

  Widget section(String text, int count, IconData icon) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Row(
      children: [
        Icon(icon, color: colors.primary),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            '$text · $count',
            style: fonts.titleLarge?.copyWith(
              fontFamily: 'AtlasSerif',
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    ),
  );
  Widget header() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.source_outlined, color: colors.onSecondaryContainer),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.file['name'],
                    style: fonts.titleMedium?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [
                atlas.title,
                sourceId == null
                    ? t('Nový pramen', 'New source')
                    : t('Pramen', 'Source'),
                sourceName,
              ].join(' · '),
              style: TextStyle(color: colors.onSecondaryContainer),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: widget.preview,
                  icon: const Icon(Icons.visibility_outlined),
                  label: Text(t('Zobrazit doklad', 'View document')),
                ),
                TextButton.icon(
                  onPressed: newSource,
                  icon: Icon(
                    sourceId == null ? Icons.edit_outlined : Icons.add,
                  ),
                  label: Text(
                    sourceId == null
                        ? t('Upravit název pramene', 'Edit source title')
                        : t('Nový pramen', 'New source'),
                  ),
                ),
                if (atlas.sources.isNotEmpty)
                  TextButton.icon(
                    onPressed: chooseSource,
                    icon: const Icon(Icons.menu_book_outlined),
                    label: Text(t('Vybrat pramen', 'Choose source')),
                  ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Text(
        t(
          'Ověřte údaje podle originálu. U každé osoby vyberte kartu v rodokmenu nebo založení nové osoby. Ostatní se vynechají. Rodinné vazby potvrďte zvlášť dole.',
          'Check the details against the original. Choose an existing profile or a new person for each entry you want to keep. Other entries are skipped. Select relationships separately below.',
        ),
      ),
      if (scan.warning.isNotEmpty) notice(scan.warning, warning: true),
      section(
        t('Osoby v dokladu', 'People in the document'),
        scan.people.length,
        Icons.groups_outlined,
      ),
    ],
  );

  String evidence(String page, String quote, bool uncertain) => [
    if (uncertain) t('Nejisté čtení', 'Uncertain reading'),
    if (page.isNotEmpty) '${t("str.", "p.")} $page',
    if (quote.isNotEmpty) '„$quote“',
  ].join(' · ');
  Widget detail(String s, {bool warning = false}) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      s,
      style: fonts.bodySmall?.copyWith(
        color: warning ? colors.error : colors.onSurfaceVariant,
      ),
    ),
  );

  Widget extracted(ScanPerson p, int number) {
    final extra = [
      if (p.role.isNotEmpty && p.role != label(p)) p.role,
      if (p.maiden.isNotEmpty) '${t("roz.", "née")} ${p.maiden}',
      if (p.sex != 'U') sexes[p.sex],
    ].join(' · ');
    final ref = evidence(p.page, p.evidence, p.uncertain);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: p.include
                  ? colors.primary
                  : colors.surfaceContainerHighest,
              foregroundColor: p.include
                  ? colors.onPrimary
                  : colors.onSurfaceVariant,
              child: p.include
                  ? const Icon(Icons.check, size: 18)
                  : Text('$number'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label(p),
                style: fonts.titleLarge?.copyWith(
                  fontFamily: 'AtlasSerif',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            IconButton(
              onPressed: () => editPerson(p),
              tooltip: t('Upravit přečtené údaje', 'Edit extracted details'),
              icon: const Icon(Icons.edit_outlined, size: 19),
            ),
          ],
        ),
        if (extra.isNotEmpty)
          Text(extra, style: fonts.labelLarge?.copyWith(color: colors.primary)),
        if (ref.isNotEmpty) detail(ref, warning: p.uncertain),
        if (p.events.isNotEmpty) const Divider(height: 22),
        for (final e in p.events) eventTile(p, e),
      ],
    );
  }

  Widget eventTile(ScanPerson p, ScanEvent e) {
    final text = [
      widget.eventLabel(e.type),
      e.date,
      e.place,
      e.value,
      e.detail,
    ].where((s) => s.isNotEmpty).join(' · ');
    final ref = evidence(e.page, e.evidence, e.uncertain);
    final target = atlas.people[p.targetId];
    final recorded =
        target?.events
            .where((v) => v['type'] == e.type)
            .map(
              (v) => [
                v['date'],
                v['datePhrase'],
                v['place'],
                v['value'],
                v['detail'],
              ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
            )
            .where((v) => v.isNotEmpty)
            .join('\n') ??
        '';
    return CheckboxListTile(
      value: p.include && e.include,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      onChanged: !p.include
          ? null
          : (v) => setState(() {
              e.include = v!;
              matches.remove(p.id);
            }),
      title: Text(
        text,
        style: fonts.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: ref.isEmpty && recorded.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (ref.isNotEmpty) detail(ref, warning: e.uncertain),
                if (recorded.isNotEmpty)
                  detail('${t("V rodokmenu", "In the tree")} · $recorded'),
              ],
            ),
      secondary: IconButton(
        onPressed: () => editEvent(p, e),
        tooltip: t('Upravit událost', 'Edit event'),
        icon: const Icon(Icons.edit_outlined, size: 17),
      ),
    );
  }

  Widget assign(ScanPerson p) {
    final results = matches.putIfAbsent(
      p.id,
      () => matchRecordPerson(atlas, p, en: widget.en),
    );
    final target = atlas.people[p.targetId];
    final manual =
        target != null && !results.any((m) => m.person.id == target.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('Porovnání s rodokmenem', 'Compare with tree'),
          style: fonts.titleSmall?.copyWith(color: colors.primary),
        ),
        if (results.isEmpty && !manual)
          detail(t('Žádná zřejmá shoda', 'No clear match')),
        if (manual) candidate(p, RecordMatch(target, 0, const [], const [])),
        for (final match in results) candidate(p, match),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              selected: p.include && target == null,
              avatar: p.include && target == null
                  ? null
                  : const Icon(Icons.person_add_alt_1_outlined, size: 17),
              label: Text(t('Nová osoba', 'New person')),
              onSelected: (v) => setTarget(p, include: v),
            ),
            if (atlas.people.isNotEmpty)
              TextButton.icon(
                onPressed: () => pick(p),
                icon: const Icon(Icons.search, size: 19),
                label: Text(t('Najít osobu', 'Find person')),
              ),
            ChoiceChip(
              selected: !p.include,
              label: Text(t('Vynechat', 'Skip')),
              onSelected: (_) => setTarget(p, include: false),
            ),
          ],
        ),
        if (target != null)
          CheckboxListTile(
            value: p.includeDetails,
            onChanged: (v) => setState(() => p.includeDetails = v!),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              t(
                'Doplnit chybějící údaje o jménu a pohlaví',
                'Fill missing names and sex',
              ),
              style: fonts.bodyMedium,
            ),
          ),
      ],
    );
  }

  Widget candidate(ScanPerson p, RecordMatch match) {
    final q = match.person, selected = p.targetId == match.person.id;
    final info = [
      if (q.birthPlace.isNotEmpty) q.birthPlace,
      if (match.reasons.isNotEmpty)
        '${t("Shoda", "Match")} · ${match.reasons.join(" · ")}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        clipBehavior: Clip.antiAlias,
        color: selected ? colors.primaryContainer : colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          horizontalTitleGap: 8,
          leading: Icon(
            selected ? Icons.check_circle : Icons.radio_button_unchecked,
            color: selected ? colors.primary : colors.outline,
          ),
          title: Text(q.pickerLabel, style: fonts.titleSmall),
          subtitle: info.isEmpty && match.conflicts.isEmpty
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (info.isNotEmpty) detail(info),
                    if (match.conflicts.isNotEmpty)
                      detail(match.conflicts.join(' · '), warning: true),
                  ],
                ),
          onTap: () => setTarget(p, id: q.id),
        ),
      ),
    );
  }

  Widget person(ScanPerson p, int number) => Card.outlined(
    key: ValueKey('record-person-${p.id}'),
    margin: const EdgeInsets.only(bottom: 12),
    color: colors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: p.include ? colors.primary : colors.outlineVariant,
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (_, constraints) =>
            constraints.maxWidth >= 720 &&
                MediaQuery.textScalerOf(context).scale(14) < 20
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: extracted(p, number)),
                  const SizedBox(width: 24),
                  Expanded(child: assign(p)),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  extracted(p, number),
                  const Divider(height: 24),
                  assign(p),
                ],
              ),
      ),
    ),
  );

  Widget linkTile(ScanLink link, Map<String, String> labels) {
    final first = labels[link.from]!, second = labels[link.to]!;
    final a = people[link.from]!, b = people[link.to]!;
    final enabled = a.include && b.include;
    final ref = evidence(link.page, link.evidence, link.uncertain);
    final pair = link.kind == 'parent'
        ? '${t("Rodič", "Parent")} · $first\n${t("Dítě", "Child")} · $second'
        : '$first + $second';
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 8),
      child: CheckboxListTile(
        value: enabled && link.include,
        onChanged: enabled ? (v) => setState(() => link.include = v!) : null,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        title: Text(pair, style: fonts.titleSmall),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (link.kind != 'parent')
              Text(
                [
                  relations[link.kind],
                  if (link.date.isNotEmpty) link.date,
                ].join(' · '),
              ),
            if (ref.isNotEmpty) detail(ref, warning: link.uncertain),
            if (!enabled)
              detail(
                t('Nejdřív vyberte obě osoby.', 'Select both people first.'),
              ),
          ],
        ),
        secondary: IconButton(
          tooltip: t('Upravit vazbu', 'Edit relationship'),
          onPressed: () => editLink(link, first, second),
          icon: const Icon(Icons.edit_outlined, size: 18),
        ),
      ),
    );
  }

  Future<void> previewChanges() async {
    try {
      final draft = prepareRecordImport(
        atlas,
        scan,
        file: widget.file,
        sourceTitle: title,
        sourceId: sourceId,
        en: widget.en,
      );
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(t('Náhled změn', 'Preview changes')),
          content: SizedBox(
            width: 610,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${atlas.title} · $sourceName', style: fonts.titleMedium),
                if (draft.warnings.isNotEmpty)
                  notice(draft.warnings.join('\n\n'), warning: true),
                if (draft.changes.isEmpty)
                  notice(
                    t(
                      'V projektu už jsou všechny vybrané údaje nebo je nelze bezpečně doplnit.',
                      'The selected data already exists or could not be safely added.',
                    ),
                  ),
                for (final change in draft.changes)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check, size: 18, color: colors.primary),
                        const SizedBox(width: 8),
                        Expanded(child: Text(change)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('Zpět ke kontrole', 'Back to review')),
            ),
            if (draft.changes.isNotEmpty)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(t('Uložit změny', 'Save changes')),
              ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      widget.save(draft);
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      final text = switch (error) {
        FormatException() => error.message,
        StaleProjectEdit() => t(
          'Projekt se mezitím změnil. Nic se neuložilo. Otevřete doklad znovu nad aktuálním rodokmenem.',
          'The project changed. Nothing was saved. Reopen this document with the updated tree.',
        ),
        _ => t(
          'Návrh nelze uložit. Zkontrolujte výběr osob a vazeb a dostupné místo v zařízení.',
          'Cannot save the proposal. Check the people and relationships and available device storage.',
        ),
      };
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(t('Změny se neuložily', 'Changes were not saved')),
          content: Text(text),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('Zavřít', 'Close')),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = recordPersonLabels(atlas, scan, widget.en);
    final count = scan.people.where((p) => p.include).length;
    final links = scan.links.where((l) => l.include).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('Kontrola dokladu', 'Review document')),
        actions: [
          IconButton(
            onPressed: widget.preview,
            icon: const Icon(Icons.visibility_outlined),
            tooltip: t('Zobrazit originál', 'View original'),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 24),
              itemCount:
                  1 +
                  scan.people.length +
                  (scan.links.isEmpty ? 0 : 1 + scan.links.length),
              itemBuilder: (_, index) {
                if (index == 0) return header();
                if (index <= scan.people.length) {
                  return person(scan.people[index - 1], index);
                }
                final i = index - scan.people.length - 1;
                return i == 0
                    ? section(
                        t('Rodinné vazby', 'Family relationships'),
                        scan.links.length,
                        Icons.account_tree_outlined,
                      )
                    : linkTile(scan.links[i - 1], labels);
              },
            ),
          ),
        ),
      ),
      bottomNavigationBar: Material(
        color: colors.surface,
        elevation: 4,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1092),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        '${t("Osoby", "People")} $count/${scan.people.length}   ·   ${t("Vazby", "Links")} $links/${scan.links.length}',
                        style: fonts.labelLarge,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      fit: FlexFit.loose,
                      child: FilledButton(
                        onPressed: count == 0 ? null : previewChanges,
                        child: Text(
                          t('Náhled změn', 'Preview changes'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
