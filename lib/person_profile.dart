part of 'main.dart';

typedef _ProfileAction = Future<void> Function(Future<void> Function());

// Arrange a copy for display. Keep the saved event order and dates intact.
List<Json> _profileEventOrder(List<Json> events) {
  final dated = <({Json event, int year, int? day, int phase, int index})>[];
  final births = <Json>[],
      other = <Json>[],
      deaths = <Json>[],
      burials = <Json>[];
  for (final (index, e) in events.indexed) {
    final phase = isNegatedEvent(e)
        ? 1
        : switch (e['type']) {
            'BIRT' => 0,
            'DEAT' => 2,
            'BURI' => 3,
            _ => 1,
          };
    final year = approximateYear(e['date'], e['datePhrase']);
    if (year == null) {
      [births, other, deaths, burials][phase].add(e);
      continue;
    }
    final date = (e['date'] as String).trim();
    final text = date.isEmpty
        ? (e['datePhrase'] as String? ?? '').trim()
        : date;
    final parts = calendarDateParts(text);
    dated.add((
      event: e,
      year: year,
      phase: phase,
      index: index,
      // A burial known only to the month follows a death in that month.
      day: parts == null
          ? recordMonthDay(text)
          : parts.month * 100 + (parts.day ?? (phase == 3 ? 32 : 0)),
    ));
  }
  // For a shared year keep uncertain entries in their original order within
  // each life phase. Sort only the slots with a known month by calendar date.
  dated.sort((a, b) {
    if (a.year != b.year) return a.year.compareTo(b.year);
    if (a.phase != b.phase) return a.phase.compareTo(b.phase);
    return a.index.compareTo(b.index);
  });
  final precise = dated.where((row) => row.day != null).toList()
    ..sort((a, b) {
      if (a.year != b.year) return a.year.compareTo(b.year);
      if (a.day != b.day) return a.day!.compareTo(b.day!);
      if (a.phase != b.phase) return a.phase.compareTo(b.phase);
      return a.index.compareTo(b.index);
    });
  var next = 0;
  final ordered = [
    for (final row in dated)
      row.day == null ? row.event : precise[next++].event,
  ];
  final funeral = ordered.indexWhere(
    (e) => Person.recordsDeath(e) && e['type'] == 'BURI',
  );
  ordered.insertAll(funeral < 0 ? ordered.length : funeral, deaths);
  ordered.addAll(burials);
  final end = ordered.indexWhere(Person.recordsDeath);
  ordered.insertAll(end < 0 ? ordered.length : end, other);
  return [...births, ...ordered];
}

extension _Profiles on _HomeState {
  Future<void> profile(String initialId) async {
    // One route and messenger for the entire visit. The chart and its own
    // history remain mounted, even when browsing several relatives.
    final trail = [initialId];
    final reduced = MediaQuery.disableAnimationsOf(context);
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: t('Zavřít', 'Close'),
      barrierColor: const Color(0x29000000),
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 310),
      transitionBuilder: (ctx, animation, _, child) {
        final sidebar = _HomeState._hasSidebar(ctx);
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: sidebar ? _HomeState._sidebarWidth : 0,
            ),
            child: SlideTransition(
              position: Tween(begin: const Offset(1, 0), end: Offset.zero)
                  .chain(CurveTween(curve: Curves.easeInOutCubic))
                  .animate(animation),
              child: child,
            ),
          ),
        );
      },
      pageBuilder: (ctx, _, _) => ScaffoldMessenger(
        key: sheetMessenger,
        child: StatefulBuilder(
          builder: (ctx, refresh) {
            void close() => Navigator.of(ctx).pop();
            void back() {
              if (trail.length == 1) {
                close();
              } else {
                refresh(trail.removeLast);
              }
            }

            void visit(String id) => refresh(() {
              final prior = trail.indexOf(id);
              if (prior < 0) {
                trail.add(id);
              } else {
                trail.removeRange(prior + 1, trail.length);
              }
            });
            Future<void> act(Future<void> Function() task) async {
              await guard(task);
              if (ctx.mounted) refresh(() {});
            }

            return PopScope<void>(
              canPop: trail.length == 1,
              onPopInvokedWithResult: (popped, _) {
                if (!popped && ctx.mounted) back();
              },
              child: Scaffold(
                key: const ValueKey('person-profile'),
                body: ValueListenableBuilder<int>(
                  valueListenable: externalUpdates,
                  builder: (ctx, _, _) {
                    final person = data.people[trail.last];
                    return LayoutBuilder(
                      builder: (ctx, constraints) {
                        final width = constraints.maxWidth;
                        return _ProfileViewport(
                          key: ValueKey(trail.last),
                          header: (scrolled) => _profileHeader(
                            ctx,
                            width,
                            back,
                            close,
                            person == null
                                ? null
                                : () => act(() => editPerson(person)),
                            scrolled ? person?.name : null,
                          ),
                          body: person == null
                              ? Center(
                                  child: Text(
                                    t(
                                      'Osoba byla mezitím odstraněna.',
                                      'This person has been deleted.',
                                    ),
                                  ),
                                )
                              : _profileBody(
                                  ctx,
                                  person,
                                  width,
                                  act,
                                  visit,
                                  back,
                                ),
                        );
                      },
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _profileHeader(
    BuildContext ctx,
    double width,
    VoidCallback back,
    VoidCallback close,
    VoidCallback? edit,
    String? name,
  ) {
    final theme = Theme.of(ctx);
    final full = width > MediaQuery.textScalerOf(ctx).scale(540);
    final editLabel = t('Upravit', 'Edit');
    final backLabel = t('Zpět', 'Back');
    return Material(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: full ? 18 : 4,
          vertical: full ? 10 : 4,
        ),
        child: Row(
          children: [
            if (full)
              Tooltip(
                message: backLabel,
                child: TextButton.icon(
                  onPressed: back,
                  icon: const Icon(Icons.arrow_back, size: 20),
                  label: Text(backLabel),
                ),
              )
            else
              IconButton(
                tooltip: backLabel,
                onPressed: back,
                icon: const Icon(Icons.arrow_back),
              ),
            if (full)
              const SizedBox(height: 22, child: VerticalDivider(width: 32)),
            Expanded(
              child: Text(
                name ?? t('Karta osoby', 'Person details'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'AtlasSerif',
                  fontSize: full ? 22 : 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (edit != null)
              if (full)
                Tooltip(
                  message: editLabel,
                  child: FilledButton.icon(
                    onPressed: edit,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: Text(editLabel),
                  ),
                )
              else
                IconButton(
                  tooltip: editLabel,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: edit,
                ),
            if (full) const SizedBox(width: 12),
            IconButton(
              tooltip: t('Zavřít', 'Close'),
              onPressed: close,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  Widget _profileBody(
    BuildContext ctx,
    Person p,
    double width,
    _ProfileAction act,
    ValueChanged<String> visit,
    VoidCallback back,
  ) {
    final id = p.id;
    final scheme = Theme.of(ctx).colorScheme;
    final desktop = width >= 820 && !androidPhone;
    final twoColumns =
        desktop && width >= MediaQuery.textScalerOf(ctx).scale(790);
    final gap = width >= 700 ? 20.0 : 12.0;
    Widget cardAction(String label, IconData icon, VoidCallback run) => desktop
        ? TextButton.icon(
            icon: Icon(icon, size: 17),
            label: Text(label),
            onPressed: run,
          )
        : IconButton(
            tooltip: label,
            icon: Icon(icon, size: 20),
            onPressed: run,
          );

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
    final summary = Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _profileIdentity(ctx, p, act),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 12 : 4,
              vertical: 3,
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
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
                      back();
                    }
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final family = _ProfileSection(
      icon: Icons.family_restroom,
      title: t('Rodina', 'Family'),
      count: relatives.values.expand((ids) => ids).toSet().length,
      toolbar: _FamilyActions(
        t: t,
        link: data.people.length > 1 ? () => act(() => linkFamily(id)) : null,
        path: data.people.length > 1 ? () => act(() => relatePath(id)) : null,
        add: (role) => act(() => relation(id, role)),
      ),
      children: [
        for (final entry in relatives.entries) ...[
          const Divider(height: 20),
          _profileRelatives(ctx, entry.key, entry.value, visit),
        ],
        if (families.isNotEmpty)
          ExpansionTile(
            key: const PageStorageKey("relationships"),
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
                              : t('Neuvedení rodiče', 'Unnamed parents'))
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
                    onPressed: () => act(() => changeFamily(f.id, id)),
                    icon: const Icon(Icons.tune),
                  ),
                ),
            ],
          ),
      ],
    );
    final events = _profileEvents(ctx, p, act);
    final documents = _ProfileSection(
      title: t('Fotografie a dokumenty', 'Photos and documents'),
      icon: Icons.folder_open_outlined,
      count: mediaIds.length,
      children: [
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
                onPressed: () =>
                    act(() => chooseExistingMedia(mediaIds, person: id)),
                icon: const Icon(Icons.folder_open_outlined),
                label: Text(t('Vybrat z Pramenů', 'Choose from Sources')),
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
    );
    final note = p.note.isEmpty
        ? null
        : _ProfileSection(
            title: t('Poznámka nebo vzpomínka', 'Note or memory'),
            icon: Icons.format_quote_rounded,
            children: [
              SelectableText(
                p.note,
                style: const TextStyle(fontSize: 15, height: 1.55),
              ),
            ],
          );

    final inset = ((width - 1380) / 2).clamp(gap, double.infinity);
    return ListView(
      key: PageStorageKey('profile-$id'),
      padding: EdgeInsets.fromLTRB(inset, gap, inset, gap + 20),
      children: [
        summary,
        SizedBox(height: gap),
        if (twoColumns)
          _ProfileColumns(
            gap: gap,
            familyAndNote: Column(spacing: gap, children: [family, ?note]),
            events: events,
            documents: documents,
          )
        else
          Column(spacing: gap, children: [family, events, ?note, documents]),
      ],
    );
  }

  Widget _profileIdentity(BuildContext ctx, Person p, _ProfileAction act) {
    final scheme = Theme.of(ctx).colorScheme;
    const gold = Color(0xffebd8a8);
    const ivory = Color(0xfffffcf4);
    final facts = [
      p.years,
      if (p.maiden.isNotEmpty) '${t("roz.", "born")} ${p.maiden}',
      if (p.sex == 'M') t('Muž', 'Male'),
      if (p.sex == 'F') t('Žena', 'Female'),
      if (p.sex == 'X') t('Jiné', 'Other'),
    ];
    final death = p.death;
    final deathPlace = death != null && !isNegatedEvent(death)
        ? death['place'] ?? ''
        : '';
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final full = constraints.maxWidth >= 680;
        final size = full ? 86.0 : 56.0;
        Widget place(String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.place_outlined, size: 16, color: gold),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                text,
                style: const TextStyle(fontSize: 13, color: ivory),
              ),
            ),
          ],
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: scheme.brightness == Brightness.dark
                  ? const [Color(0xff173326), Color(0xff274638)]
                  : const [Color(0xff214532), Color(0xff38604b)],
            ),
          ),
          child: Stack(
            alignment: Alignment.centerRight,
            children: [
              if (full)
                Positioned(
                  right: 14,
                  child: ExcludeSemantics(
                    child: Opacity(
                      opacity: .14,
                      child: _AtlasLogo(202, onForest: true),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: full ? 28 : 15,
                  vertical: full ? 24 : 18,
                ),
                child: Row(
                  children: [
                    _profilePortrait(p, size, act),
                    SizedBox(width: full ? 22 : 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              p.name,
                              style: TextStyle(
                                height: 1.18,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'AtlasSerif',
                                color: ivory,
                                fontSize: full ? 33 : 23,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            facts.join('  ·  '),
                            style: TextStyle(
                              color: gold,
                              fontSize: full ? 16 : 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (p.birthPlace.isNotEmpty || deathPlace.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Wrap(
                                spacing: 20,
                                runSpacing: 4,
                                children: [
                                  if (p.birthPlace.isNotEmpty)
                                    place(
                                      '${t("Místo narození", "Place of birth")} · ${p.birthPlace}',
                                    ),
                                  if (deathPlace.isNotEmpty)
                                    place(
                                      '${t("Místo úmrtí", "Place of death")} · $deathPlace',
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _profileRelatives(
    BuildContext ctx,
    String role,
    Set<String> ids,
    ValueChanged<String> visit,
  ) {
    final scheme = Theme.of(ctx).colorScheme;
    final label = Text(
      role,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: scheme.onSurfaceVariant,
      ),
    );
    final people = ids.isEmpty
        ? Text(
            t('Neuvedeno', 'Not recorded'),
            style: TextStyle(color: scheme.onSurfaceVariant),
          )
        : Column(
            children: [
              for (final id in ids)
                if (data.people[id] case final person?)
                  InkWell(
                    key: ValueKey('relative-$role-$id'),
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => visit(id),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          PersonAvatar(person, t, radius: 16),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  person.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (person.years != '… – …')
                                  Text(
                                    person.years,
                                    style: Theme.of(ctx).textTheme.bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 19,
                            color: scheme.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          );
    return LayoutBuilder(
      builder: (ctx, constraints) {
        if (constraints.maxWidth < MediaQuery.textScalerOf(ctx).scale(350)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 5,
            children: [label, people],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Padding(
                padding: EdgeInsets.only(top: ids.isEmpty ? 0 : 12),
                child: label,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(flex: 7, child: people),
          ],
        );
      },
    );
  }

  Widget _profileEvents(BuildContext ctx, Person person, _ProfileAction act) {
    final id = person.id;
    final scheme = Theme.of(ctx).colorScheme;
    final ordered = _profileEventOrder(person.events);
    final citations = {for (final c in data.citations) c['id']: c};
    final sources = {for (final source in data.sources) source['id']: source};
    final media = {for (final file in data.media) file['id']: file};
    Widget entry(int index) {
      final e = ordered[index];
      final refs = [
        for (final cid in strings(e['citations']).toSet()) ?citations[cid],
      ];
      // A file can be attached both to a citation and to its source. Give
      // priority to the specific record and never include sibling citations.
      final fileIds = {for (final ref in refs) ...strings(ref['media'])};
      final citationFileCount = fileIds.length;
      for (final source in refs.map((ref) => ref['source']).toSet()) {
        fileIds.addAll(strings(sources[source]?['media']));
      }
      final files = [for (final id in fileIds) media[id]!];
      final title = [
        eventLabel(e['type']),
        e['value'] ?? '',
        displayDate(e['date'], e['datePhrase']),
      ].where((s) => s != '').join(' · ');
      final details = [
        e['place'],
        e['classification'],
        e['detail'],
      ].whereType<String>().where((s) => s.isNotEmpty).join('\n');
      final icon = switch (e['type']) {
        'BIRT' => Icons.child_care_outlined,
        'DEAT' || 'BURI' => Icons.local_florist_outlined,
        'BAPM' || 'CHR' => Icons.water_drop_outlined,
        'OCCU' => Icons.work_outline,
        'MARR' => Icons.favorite_border,
        'EDUC' => Icons.school_outlined,
        'RESI' => Icons.home_outlined,
        'EMIG' || 'IMMI' => Icons.explore_outlined,
        _ => Icons.event_outlined,
      };
      Widget header(Widget? toggles) {
        final actions = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: t('Připojit citaci', 'Link citation'),
              icon: const Icon(Icons.bookmark_add_outlined, size: 20),
              onPressed: () => act(() => linkCitation(id, e['id'])),
            ),
            IconButton(
              tooltip: t('Odstranit událost', 'Delete event'),
              color: scheme.error,
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () => act(() => deleteEvent(ctx, id, e)),
            ),
          ],
        );
        return InkWell(
          onTap: () => act(() => editEvent(id, e)),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 12),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(
                      icon,
                      size: 21,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          if (details.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                details,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (toggles != null &&
                      constraints.maxWidth <
                          MediaQuery.textScalerOf(context).scale(460))
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (constraints.maxWidth * .46).clamp(
                          96.0,
                          double.infinity,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [actions, toggles],
                      ),
                    )
                  else ...[
                    if (toggles != null) ...[const SizedBox(width: 8), toggles],
                    actions,
                  ],
                ],
              ),
            ),
          ),
        );
      }

      return Stack(
        key: ValueKey("profile-event-${e['id']}"),
        children: [
          if (index < ordered.length - 1)
            Positioned(
              left: 17,
              top: 24,
              bottom: 0,
              child: Container(width: 1, color: scheme.outlineVariant),
            ),
          if (index > 0)
            Positioned(
              left: 17,
              top: 0,
              height: 24,
              child: Container(width: 1, color: scheme.outlineVariant),
            ),
          if (refs.isEmpty)
            header(null)
          else
            _EventReferences(
              header: header,
              eventId: e['id'],
              citations: refs,
              citationName: citationName,
              files: files,
              citationFileCount: citationFileCount,
              open: (index) => act(() => showAttachments(files, index)),
              t: t,
            ),
        ],
      );
    }

    return _ProfileSection(
      title: t('Životní události', 'Life events'),
      icon: Icons.timeline,
      count: ordered.length,
      action: IconButton.filledTonal(
        tooltip: t('Přidat', 'Add'),
        icon: const Icon(Icons.add),
        onPressed: () => act(() => editEvent(id)),
      ),
      children: [
        if (ordered.isEmpty)
          Text(
            t(
              'Zatím nejsou zaznamenané žádné události.',
              'No events recorded yet.',
            ),
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        for (var i = 0; i < ordered.length; i++) entry(i),
      ],
    );
  }
}

// Keep the identity in view while editing long lists of events and files.
// Metrics also arrive when returning to a saved scroll position.
class _ProfileViewport extends StatefulWidget {
  const _ProfileViewport({super.key, required this.header, required this.body});
  final Widget Function(bool) header;
  final Widget body;

  @override
  State<_ProfileViewport> createState() => _ProfileViewportState();
}

class _ProfileViewportState extends State<_ProfileViewport> {
  bool _scrolled = false;

  bool _track(int depth, ScrollMetrics metrics) {
    if (depth != 0 || metrics.axis != Axis.vertical) return false;
    final scrolled = metrics.pixels > 100;
    if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    return false;
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      widget.header(_scrolled),
      const Divider(height: 1),
      Expanded(
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (n) => _track(n.depth, n.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (n) => _track(n.depth, n.metrics),
            child: widget.body,
          ),
        ),
      ),
    ],
  );
}

// Lay out the three sections in one pass so files appear on the shorter
// side immediately, even when relationships or event attachments expand.
class _ProfileColumns extends MultiChildRenderObjectWidget {
  _ProfileColumns({
    required this.gap,
    required Widget familyAndNote,
    required Widget events,
    required Widget documents,
  }) : super(children: [familyAndNote, events, documents]);

  final double gap;

  @override
  _RenderProfileColumns createRenderObject(BuildContext context) =>
      _RenderProfileColumns(gap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderProfileColumns renderObject,
  ) {
    renderObject.gap = gap;
  }
}

class _ColumnData extends ContainerBoxParentData<RenderBox> {}

class _RenderProfileColumns extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ColumnData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ColumnData> {
  _RenderProfileColumns(this._gap);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ColumnData) child.parentData = _ColumnData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final leftWidth = (width - _gap) * 10 / 21;
    final rightX = leftWidth + _gap;
    final rightWidth = width - rightX;

    double place(RenderBox child, double columnWidth, Offset offset) {
      child.layout(
        BoxConstraints.tightFor(width: columnWidth),
        parentUsesSize: true,
      );
      (child.parentData! as _ColumnData).offset = offset;
      return offset.dy + child.size.height;
    }

    final left = firstChild!;
    final leftBottom = place(left, leftWidth, Offset.zero);
    final rightBottom = place(childAfter(left)!, rightWidth, Offset(rightX, 0));
    final filesOnLeft = leftBottom < rightBottom;
    final filesBottom = place(
      lastChild!,
      filesOnLeft ? leftWidth : rightWidth,
      filesOnLeft
          ? Offset(0, leftBottom + _gap)
          : Offset(rightX, rightBottom + _gap),
    );
    final otherBottom = filesOnLeft ? rightBottom : leftBottom;
    size = constraints.constrain(
      Size(width, filesBottom > otherBottom ? filesBottom : otherBottom),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _FamilyActions extends StatelessWidget {
  const _FamilyActions({
    required this.t,
    required this.link,
    required this.path,
    required this.add,
  });
  final Tr t;
  final VoidCallback? link, path;
  final ValueChanged<String> add;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mobile = MediaQuery.sizeOf(context).width < 600;
    final size = mobile ? 48.0 : 40.0;
    final background = Color.alphaBlend(
      colors.primary.withValues(alpha: .075),
      colors.surface,
    );

    Widget button(
      String label,
      IconData icon,
      VoidCallback? run, {
      bool plus = false,
    }) => Expanded(
      child: IconButton(
        tooltip: label,
        color: colors.primary,
        onPressed: run,
        padding: EdgeInsets.zero,
        iconSize: 21,
        icon: plus
            ? SizedBox.square(
                dimension: 28,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned(left: 1, top: 2, child: Icon(icon)),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.primary,
                          border: Border.all(color: background, width: 1.5),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(1.5),
                          child: Icon(
                            Icons.add_rounded,
                            size: 12,
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : Icon(icon),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: size * 6 + 9),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: size,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              button(
                t('Propojit rodinu', 'Link a family'),
                Icons.account_tree_outlined,
                link,
              ),
              button(
                t('Příbuzenská cesta', 'Relationship path'),
                Icons.route_outlined,
                path,
              ),
              VerticalDivider(
                width: 9,
                indent: 10,
                endIndent: 10,
                color: colors.outlineVariant,
              ),
              button(
                t('Přidat rodiče', 'Add parent'),
                Icons.escalator_warning_rounded,
                () => add('parent'),
                plus: true,
              ),
              button(
                t('Přidat partnera', 'Add partner'),
                Icons.favorite_border_rounded,
                () => add('partner'),
                plus: true,
              ),
              button(
                t('Přidat sourozence', 'Add sibling'),
                Icons.people_outline_rounded,
                () => add('sibling'),
                plus: true,
              ),
              button(
                t('Přidat dítě', 'Add child'),
                Icons.child_care_outlined,
                () => add('child'),
                plus: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    required this.icon,
    required this.title,
    required this.children,
    this.count,
    this.action,
    this.toolbar,
  });
  final IconData icon;
  final String title;
  final int? count;
  final Widget? action, toolbar;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final small = MediaQuery.sizeOf(context).width < 600;
    final heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: scheme.primary, size: 22),
        const SizedBox(width: 10),
        Flexible(
          fit: toolbar == null ? FlexFit.tight : FlexFit.loose,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: small ? 19 : 21,
                      fontFamily: 'AtlasSerif',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.primary.withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        ?action,
      ],
    );
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: Padding(
        padding: EdgeInsets.all(small ? 12 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (toolbar == null) ...[
              heading,
              const SizedBox(height: 14),
            ] else
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [heading, toolbar!],
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _EventReferences extends StatefulWidget {
  const _EventReferences({
    required this.header,
    required this.eventId,
    required this.citations,
    required this.citationName,
    required this.files,
    required this.citationFileCount,
    required this.open,
    required this.t,
  });
  final Widget Function(Widget) header;
  final String eventId;
  final List<Json> citations;
  final String Function(Json) citationName;
  final List<Json> files;
  final int citationFileCount;
  final ValueChanged<int> open;
  final Tr t;
  @override
  State<_EventReferences> createState() => _EventReferencesState();
}

class _EventReferencesState extends State<_EventReferences> {
  bool citationsExpanded = false;
  bool filesExpanded = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = widget.t;
    final files = widget.files;
    Widget citationRow(Json ref) => Row(
      key: ValueKey("event-citation-${widget.eventId}-${ref['id']}"),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.menu_book_outlined, size: 16, color: scheme.primary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            widget.citationName(ref),
            style: TextStyle(color: scheme.primary, fontSize: 13),
          ),
        ),
      ],
    );

    Widget fileRow(int index) {
      final file = files[index];
      final name = file['name'] as String;
      final fromSource = index >= widget.citationFileCount;
      final kind = _fileKind(name);
      final icon = switch (kind) {
        _FileKind.pdf => Icons.picture_as_pdf_outlined,
        _FileKind.image => Icons.image_outlined,
        _FileKind.text => Icons.description_outlined,
        _ => Icons.insert_drive_file_outlined,
      };
      return Material(
        color: Color.alphaBlend(
          scheme.primary.withValues(alpha: .065),
          scheme.surface,
        ),
        borderRadius: BorderRadius.circular(9),
        child: Tooltip(
          message: name,
          child: InkWell(
            key: ValueKey("event-file-${widget.eventId}-${file['id']}"),
            borderRadius: BorderRadius.circular(9),
            onTap: () => widget.open(index),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 21,
                    color: kind == _FileKind.pdf
                        ? scheme.error
                        : scheme.primary,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (fromSource)
                          Text(
                            t('Soubor celého pramene', 'Source file'),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 5),
                  Icon(Icons.chevron_right, color: scheme.primary, size: 19),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget toggle({
      required String id,
      required IconData icon,
      required int count,
      required bool expanded,
      required String label,
      required String tooltip,
      required VoidCallback onPressed,
    }) => Semantics(
      expanded: expanded,
      label: label,
      child: Tooltip(
        message: tooltip,
        child: FilledButton(
          key: ValueKey('event-$id-toggle-${widget.eventId}'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 36),
            tapTargetSize: MaterialTapTargetSize.padded,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            backgroundColor: expanded
                ? scheme.primary
                : scheme.primary.withValues(alpha: .12),
            foregroundColor: expanded ? scheme.onPrimary : scheme.primary,
          ),
          onPressed: onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
    final toggles = Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      children: [
        toggle(
          id: 'citations',
          icon: Icons.menu_book_outlined,
          count: widget.citations.length,
          expanded: citationsExpanded,
          label: t('Citace', 'Citations'),
          tooltip: citationsExpanded
              ? t('Sbalit citace', 'Collapse citations')
              : t('Rozbalit citace', 'Expand citations'),
          onPressed: () =>
              setState(() => citationsExpanded = !citationsExpanded),
        ),
        if (files.isNotEmpty)
          toggle(
            id: 'files',
            icon: Icons.attach_file,
            count: files.length,
            expanded: filesExpanded,
            label: t('Přílohy', 'Attachments'),
            tooltip: filesExpanded
                ? t('Sbalit přílohy', 'Collapse attachments')
                : t('Rozbalit přílohy', 'Expand attachments'),
            onPressed: () => setState(() => filesExpanded = !filesExpanded),
          ),
      ],
    );

    Widget section(bool expanded, List<Widget> Function() rows) => AnimatedSize(
      alignment: Alignment.topCenter,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: expanded
          ? Padding(
              padding: const EdgeInsets.only(left: 46, bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 5,
                children: rows(),
              ),
            )
          : const SizedBox.shrink(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.header(toggles),
        section(
          citationsExpanded,
          () => [for (final ref in widget.citations) citationRow(ref)],
        ),
        if (files.isNotEmpty)
          section(
            filesExpanded,
            () => [for (var i = 0; i < files.length; i++) fileRow(i)],
          ),
      ],
    );
  }
}
