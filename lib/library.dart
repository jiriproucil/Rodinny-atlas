part of 'main.dart';

extension _Library on _HomeState {
  Widget section(String label, {VoidCallback? add}) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: 'AtlasSerif',
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (add != null)
          IconButton(
            tooltip: t('Přidat', 'Add'),
            onPressed: add,
            icon: const Icon(Icons.add_circle_outline),
          ),
      ],
    ),
  );
  Widget pageList(List<Widget> children) => ListView(
    key: ValueKey(tab),
    padding: const EdgeInsets.fromLTRB(19, 6, 19, 30),
    children: [
      for (final w in children)
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: w,
          ),
        ),
    ],
  );
  Widget command(
    IconData icon,
    String name,
    Future<void> Function() task, {
    String? subtitle,
    bool busy = false,
  }) => ListTile(
    leading: Icon(icon),
    title: Text(name),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: busy
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.chevron_right, size: 19),
    onTap: busy ? null : () => guard(task),
  );
  // GEDCOM allows an abbreviation or an author without a full title.
  // Use those in the UI without inventing a title on the source record.
  String sourceLabel(Json source) {
    for (final key in ['title', 'abbr', 'author']) {
      final value = source[key] as String?;
      if (value != null && value.trim().isNotEmpty) return value;
    }
    return "${t('Pramen bez názvu', 'Untitled source')} · ${source['id']}";
  }

  String citationName(Json c) {
    final s = data.sources.firstWhere((s) => s['id'] == c['source']);
    return [
      sourceLabel(s),
      c['page'],
    ].where((s) => s != null && s != '').join(' · ');
  }

  Future<void> sourceForm([Json? source]) async {
    final draft = _RecordFiles.source(data, source);
    final importedWithoutTitle =
        source != null &&
        (source['title'] as String? ?? '').trim().isEmpty &&
        [
          source['abbr'],
          source['author'],
        ].whereType<String>().any((v) => v.trim().isNotEmpty);
    await editForm(
      context,
      t,
      t('Pramen', 'Source'),
      [
        Field(
          'title',
          t('Název', 'Title'),
          initial: source?['title'] ?? '',
          required: !importedWithoutTitle,
        ),
        Field(
          'archive',
          t('Archiv', 'Archive'),
          initial: source?['archive'] ?? '',
          inputBuilder: (controller) => TextFormField(
            controller: controller,
            decoration: InputDecoration(
              labelText: t('Archiv', 'Archive'),
              helperText: t(
                'Kde je dokument uložený',
                'Where the document is held',
              ),
              helperMaxLines: 2,
            ),
          ),
        ),
        Field(
          'ref',
          t('Signatura', 'Reference code'),
          initial: source?['ref'] ?? '',
          inputBuilder: (controller) => ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(t('Další údaje', 'More details')),
            initiallyExpanded: (source?['ref'] ?? '') != '',
            children: [
              TextFormField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: t(
                    'Signatura (nepovinná)',
                    'Reference code (optional)',
                  ),
                  helperText: t(
                    'Kód, pod kterým archiv dokument eviduje.',
                    'The code the archive uses to identify this document.',
                  ),
                  helperMaxLines: 3,
                ),
              ),
            ],
          ),
        ),
      ],
      footer: recordFiles(draft),
      save: (r) => commit((a) {
        final record = source == null
            ? <String, dynamic>{'id': newId()}
            : a.sources.singleWhere((s) => s['id'] == source['id']);
        record.addAll(r);
        draft.saveSource(a, record);
        if (source == null) a.sources.add(record);
      }, draft.blobs),
    );
  }

  Future<void> citationForm(String source, [Json? citation]) async {
    await editForm(
      context,
      t,
      t('Konkrétní citace', 'Source citation'),
      [
        Field(
          'page',
          t(
            'Strana, snímek nebo označení zápisu',
            'Page, image or record identifier',
          ),
          initial: citation?['page'] ?? '',
        ),
        Field('url', t('Odkaz', 'Link'), initial: citation?['url'] ?? ''),
        Field(
          'text',
          t('Přepis', 'Transcription'),
          initial: citation?['text'] ?? '',
          lines: 3,
        ),
        Field(
          'note',
          t('Poznámka', 'Note'),
          initial: citation?['note'] ?? '',
          lines: 2,
        ),
      ],
      save: (r) => commit((a) {
        if (citation == null) {
          a.citations.add({
            'id': newId(),
            'source': source,
            'media': <String>[],
            ...r,
          });
        } else {
          a.citations.singleWhere((s) => s['id'] == citation['id']).addAll(r);
        }
      }),
    );
  }

  Widget deleteRecordButton({
    required String label,
    required String Function() description,
    required void Function(Atlas) remove,
  }) => IconButton(
    tooltip: label,
    color: Theme.of(context).colorScheme.error,
    icon: const Icon(Icons.delete_outline),
    onPressed: () => guard(() async {
      final confirmed = await confirm(
        context,
        t,
        '$label?',
        description(),
        action: t('Odstranit', 'Delete'),
      );
      if (confirmed && mounted) commit(remove);
    }),
  );

  Widget sourcesPage() => DefaultTabController(
    key: ValueKey('sources-${vault.current}'),
    length: 2,
    child: Column(
      children: [
        if (!compactSearch)
          TabBar(
            tabs: [
              Tab(text: t('Katalog', 'Catalogue')),
              Tab(text: t('Soubory', 'Files')),
            ],
          ),
        Expanded(
          child: TabBarView(children: [sourceCatalogue(), mediaLibrary()]),
        ),
      ],
    ),
  );

  Widget libraryToolbar({
    required String searchLabel,
    required String searchText,
    required ValueChanged<String> onSearch,
    required String addLabel,
    required VoidCallback add,
    bool scan = false,
  }) => Padding(
    padding: shortDialog(context)
        ? const EdgeInsets.symmetric(horizontal: 8, vertical: 3)
        : const EdgeInsets.fromLTRB(16, 14, 16, 8),
    child: LayoutBuilder(
      builder: (_, bounds) => Row(
        children: [
          Expanded(
            child: TextFormField(
              initialValue: searchText,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: searchLabel,
                suffixIcon: compactSearch
                    ? IconButton(
                        tooltip: t('Skrýt klávesnici', 'Hide keyboard'),
                        icon: const Icon(Icons.keyboard_hide_outlined),
                        onPressed: () => FocusScope.of(context).unfocus(),
                      )
                    : null,
              ),
              onChanged: onSearch,
            ),
          ),
          const SizedBox(width: 10),
          if (scan && !compactSearch) ...[
            if (bounds.maxWidth >= 770 &&
                MediaQuery.textScalerOf(context).scale(14) <= 16)
              FilledButton.tonalIcon(
                onPressed: () => guard(readRecord),
                icon: const Icon(Icons.document_scanner_outlined),
                label: Text(scanLabel),
              )
            else
              IconButton.filledTonal(
                tooltip: scanLabel,
                onPressed: () => guard(readRecord),
                icon: const Icon(Icons.document_scanner_outlined),
              ),
            const SizedBox(width: 6),
          ],
          if (bounds.maxWidth >= 540)
            FilledButton.icon(
              onPressed: add,
              icon: const Icon(Icons.add),
              label: Text(addLabel),
            )
          else
            IconButton.filled(
              tooltip: addLabel,
              onPressed: add,
              icon: const Icon(Icons.add),
            ),
        ],
      ),
    ),
  );

  Widget sourceCatalogue() {
    final citations = <String, List<Json>>{};
    for (final ref in data.citations) {
      (citations[ref['source']] ??= []).add(ref);
    }
    final media = {for (final file in data.media) file['id'] as String: file};
    final term = fold(catalogueQuery.trim());
    final matches =
        data.sources.where((s) {
          if (term.isEmpty) return true;
          final refs = citations[s['id']] ?? const <Json>[];
          final fields = [
            sourceLabel(s),
            s['abbr'],
            s['author'],
            s['archive'],
            s['ref'],
            for (final ref in refs) ...[
              ref['page'],
              ref['text'],
              ref['note'],
              ref['url'],
            ],
            for (final record in [s, ...refs])
              for (final id in strings(record['media'])) ...[
                media[id]?['name'],
                media[id]?['caption'],
              ],
          ];
          return fields.whereType<String>().any((v) => fold(v).contains(term));
        }).toList()..sort(
          (a, b) => fold(sourceLabel(a)).compareTo(fold(sourceLabel(b))),
        );
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          children: [
            libraryToolbar(
              searchLabel: t('Hledat v katalogu', 'Search catalogue'),
              searchText: catalogueQuery,
              onSearch: (v) => redraw(() => catalogueQuery = v),
              addLabel: t('Přidat pramen', 'Add source'),
              add: () => guard(sourceForm),
              scan: true,
            ),
            Expanded(
              child: matches.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(
                          data.sources.isEmpty
                              ? t(
                                  'Přidejte první knihu, archivní fond nebo rodinné svědectví.',
                                  'Add the first book, archive collection or family testimony.',
                                )
                              : t(
                                  'Žádný pramen neodpovídá hledání.',
                                  'No matching sources.',
                                ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                      itemCount: matches.length,
                      itemBuilder: (_, i) {
                        final s = matches[i];
                        return sourceCard(
                          s,
                          citations[s['id']] ?? const [],
                          media,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget sourceCard(Json s, List<Json> citations, Map<String, Json> files) {
    final title = sourceLabel(s);
    final fileIds = {
      ...strings(s['media']),
      for (final c in citations) ...strings(c['media']),
    };
    final gallery = [for (final id in fileIds) files[id]!];
    return Card(
      child: ExpansionTile(
        key: PageStorageKey('source-${vault.current}-${s['id']}'),
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(title),
        subtitle: Text(
          [
            if (s['author'] != title) s['author'],
            if (s['abbr'] != title) s['abbr'],
            s['archive'],
            s['ref'],
            if (citations.isNotEmpty)
              '${t("Citace", "Citations")}: ${citations.length}',
            if (fileIds.isNotEmpty)
              '${t("Soubory", "Files")}: ${fileIds.length}',
          ].whereType<String>().where((v) => v != '').join(' · '),
        ),
        trailing: deleteRecordButton(
          label: t('Odstranit pramen', 'Delete source'),
          description: () {
            final count = data.citations
                .where((c) => c['source'] == s['id'])
                .length;
            if (count == 0) {
              return "$title\n\n${t('Soubory zůstanou v Pramenech a u přiřazených osob.', 'Files stay in Sources and on linked profiles.')}";
            }
            return '$title\n\n${t('Počet citací ke smazání: $count. Odkazy u událostí se odstraní. Soubory zůstanou v Pramenech.', 'Citations to delete: $count. Event links will be removed. Files stay in Sources.')}';
          },
          remove: (a) => a.removeSource(s['id']),
        ),
        children: [
          for (final mid in strings(s['media']))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: mediaTile(
                files[mid]!,
                guard,
                open: () => openFileRecord(files[mid]!, gallery),
                source: s['id'],
              ),
            ),
          for (final c in citations)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(
                children: [
                  ListTile(
                    title: Text(
                      (c['page'] ?? '') == ''
                          ? t('Citace', 'Citation')
                          : c['page'],
                    ),
                    subtitle: Text(
                      [c['text'], c['url'], c['note']]
                          .whereType<String>()
                          .where((v) => v.isNotEmpty)
                          .join('\n'),
                    ),
                    onTap: () => guard(() => citationForm(s['id'], c)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: t('Připojit přílohu', 'Attach file'),
                          onPressed: () =>
                              guard(() => attach(citation: c['id'])),
                          icon: const Icon(Icons.attach_file),
                        ),
                        deleteRecordButton(
                          label: t('Odstranit citaci', 'Delete citation'),
                          description: () =>
                              '${citationName(c)}\n\n${t('Odkazy u událostí se odstraní. Soubory zůstanou v Pramenech.', 'Event links will be removed. Files stay in Sources.')}',
                          remove: (a) => a.removeCitations({c['id']}),
                        ),
                      ],
                    ),
                  ),
                  for (final id in strings(c['media']))
                    ListTile(
                      leading: const Icon(Icons.attachment),
                      title: Text(files[id]!['name']),
                      onTap: () =>
                          guard(() => openFileRecord(files[id]!, gallery)),
                      trailing: deleteRecordButton(
                        label: t('Odebrat přílohu', 'Remove attachment'),
                        description: () => files[id]!['name'],
                        remove: (a) => a.detachCitationMedia(c['id'], id),
                      ),
                    ),
                ],
              ),
            ),
          Wrap(
            spacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => guard(() => sourceForm(s)),
                icon: const Icon(Icons.edit_outlined),
                label: Text(t('Upravit pramen', 'Edit source')),
              ),
              TextButton.icon(
                onPressed: () => guard(() => citationForm(s['id'])),
                icon: const Icon(Icons.add),
                label: Text(t('Přidat citaci', 'Add citation')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String status(String s) =>
      ({
        'pending': t('K ověření', 'To verify'),
        'negative': t('Bez nálezu', 'No match'),
        'verified': t('Ověřeno', 'Verified'),
      })[s] ??
      s;
  bool closedResearch(String? value) =>
      value == 'negative' || value == 'verified';

  Future<String?> noteForm([Json? old]) async {
    final draft = _RecordFiles.journal(old);
    final project = vault.current;
    final oldStatus = old?['status'] as String?;
    final result = await editForm(
      context,
      t,
      t('Zápis do deníku', 'Research entry'),
      [
        Field(
          'title',
          t('Název nebo otázka', 'Title or research question'),
          initial: old?['title'] ?? '',
          required: true,
        ),
        Field(
          'status',
          t('Výsledek hledání', 'Research status'),
          initial: old?['status'] ?? 'pending',
          choices: {
            for (final k in ['pending', 'negative', 'verified']) k: status(k),
            if (oldStatus != null && oldStatus.isNotEmpty)
              oldStatus: status(oldStatus),
          },
        ),
        Field(
          'date',
          t('Datum hledání', 'Search date'),
          initial: old == null
              ? DateTime.now().toIso8601String().substring(0, 10)
              : old['date'] ?? '',
        ),
        Field(
          'subject',
          t('Koho nebo čeho se pátrání týká', 'Research subject'),
          initial: old?['subject'] ?? '',
        ),
        Field(
          'note',
          t(
            'Matrika, roky, strany a výsledek',
            'Register, years, pages and result',
          ),
          initial: old?['note'] ?? '',
          lines: 4,
        ),
        Field(
          'remarks',
          t('Poznámky', 'Notes'),
          initial: old?['remarks'] ?? '',
          lines: 3,
        ),
      ],
      footer: recordFiles(draft),
      save: (r) {
        if (project == null || vault.current != project) {
          throw StaleProjectEdit();
        }
        commit((a) {
          final record = old == null
              ? <String, dynamic>{'id': newId()}
              : a.journal.singleWhere((e) => e['id'] == old['id']);
          record.addAll({...r, 'person': '', 'files': draft.files});
          if (old == null) a.journal.add(record);
        }, draft.blobs);
      },
    );
    return result?['status'];
  }

  Widget journalPage() {
    final active = <Json>[], closed = <Json>[];
    final term = fold(query.trim());
    for (final entry in data.journal.reversed) {
      if (term.isNotEmpty) {
        final searchable = [
          entry['title'],
          entry['date'],
          entry['subject'],
          entry['note'],
          entry['remarks'],
          for (final file in records(entry['files'])) file['name'],
        ].whereType<String>().join(' ');
        if (!fold(searchable).contains(term)) continue;
      }
      (closedResearch(entry['status']) ? closed : active).add(entry);
    }
    return DefaultTabController(
      key: ValueKey(vault.current),
      length: 2,
      child: Builder(
        builder: (ctx) {
          Future<void> edit([Json? entry]) async {
            final outcome = await noteForm(entry);
            if (outcome != null && ctx.mounted) {
              DefaultTabController.of(ctx)
                  .animateTo(closedResearch(outcome) ? 1 : 0);
            }
          }

          return Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                children: [
                  libraryToolbar(
                    searchLabel: t('Hledat v deníku', 'Search research log'),
                    searchText: query,
                    onSearch: (value) => redraw(() => query = value),
                    addLabel: t('Nový zápis', 'New entry'),
                    add: () => guard(edit),
                  ),
                  if (!compactSearch)
                    TabBar(
                      tabs: [
                        Tab(
                          text:
                              "${t('Rozpracované', 'In progress')} (${active.length})",
                        ),
                        Tab(
                          text: "${t('Uzavřené', 'Closed')} (${closed.length})",
                        ),
                      ],
                    ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        for (final entries in [active, closed])
                          entries.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    term.isNotEmpty
                                        ? t(
                                            'Žádný zápis neodpovídá hledání.',
                                            'No matching entries.',
                                          )
                                        : entries == closed
                                        ? t(
                                            'Sem se ukládají zápisy označené „Ověřeno“ nebo „Bez nálezu“.',
                                            'Entries marked Verified or No match appear here.',
                                          )
                                        : t(
                                            'Nový zápis si založte pro otázku nebo nález, který chcete ověřit.',
                                            'Start an entry for a question or finding you want to investigate.',
                                          ),
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    8,
                                    12,
                                    20,
                                  ),
                                  itemCount: entries.length,
                                  itemBuilder: (_, i) =>
                                      journalCard(entries[i], edit),
                                ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String journalLabel(Json entry) {
    final title = (entry['title'] as String?)?.trim();
    return title == null || title.isEmpty
        ? t('Zápis bez názvu', 'Untitled entry')
        : title;
  }

  Widget journalCard(Json entry, Future<void> Function(Json) edit) {
    final files = records(entry['files']);
    final label = journalLabel(entry);
    final state = entry['status'] as String? ?? 'pending';
    final subject = entry['subject'] as String? ?? '';
    final summary = [
      status(state),
      entry['date'],
      if (files.isNotEmpty) "${t('Přílohy', 'Files')} (${files.length})",
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Card(
      child: ExpansionTile(
        key: PageStorageKey('journal-${vault.current}-${entry['id']}'),
        leading: Icon(switch (state) {
          'negative' => Icons.search_off,
          'verified' => Icons.task_alt,
          _ => Icons.pending_actions,
        }),
        title: Text(label),
        subtitle: Text(summary),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        children: [
          if (subject.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Předmět pátrání', 'Research subject')),
              subtitle: SelectionArea(child: Text(subject)),
            ),
          if ((entry['note'] ?? '') != '')
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SelectionArea(child: Text(entry['note'])),
            ),
          if ((entry['remarks'] ?? '') != '')
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Poznámky', 'Notes')),
              subtitle: SelectionArea(child: Text(entry['remarks'])),
            ),
          for (final file in files)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.attachment),
              title: Text(file['name']),
              onTap: () => guard(() => openFileRecord(file, files)),
              trailing: saveCopyButton(file),
            ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => guard(() => edit(entry)),
                icon: const Icon(Icons.edit_outlined),
                label: Text(t('Upravit zápis', 'Edit entry')),
              ),
              deleteRecordButton(
                label: t('Odstranit záznam', 'Delete entry'),
                description: () => files.isEmpty
                    ? label
                    : "$label\n\n${t('Odstraní se také soubory tohoto zápisu.', 'The files belonging to this entry will also be deleted.')}",
                remove: (a) =>
                    a.journal.removeWhere((j) => j['id'] == entry['id']),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> createProject() async {
    final r = await editForm(
      context,
      t,
      t('Nový místní projekt', 'New local project'),
      [Field('title', t('Název projektu', 'Project name'), required: true)],
    );
    if (r != null) {
      switchProject(vault.create(Transfer(Atlas(r['title']!), 'new')));
    }
  }

  Future<void> renameProject() async {
    await editForm(context, t, t('Přejmenovat projekt', 'Rename project'), [
      Field('title', t('Název', 'Name'), required: true, initial: data.title),
    ], save: (r) => commit((a) => a.title = r['title']!));
  }

  Future<void> deleteProject(ProjectListing project) async {
    final title = project.title;
    final confirmed = await confirm(
      context,
      t,
      t('Smazat projekt „$title“?', 'Delete project “$title”?'),
      t(
        'Z tohoto zařízení se trvale smaže celý rodokmen i všechny přílohy projektu.',
        'The entire family tree and all project attachments will be permanently deleted from this device.',
      ),
      action: t('Smazat', 'Delete'),
    );
    if (!confirmed || !mounted) return;
    try {
      vault.deleteProject(project.id, expected: project);
    } on StaleProjectEdit {
      redraw(() {});
      message(
        t(
          'Projekt se změnil nebo je nedostupný. Nic se nesmazalo. Zkontrolujte seznam a potvrďte smazání znovu.',
          'The project changed or is unavailable. Nothing was deleted. Review the list and confirm deletion again.',
        ),
      );
      return;
    }
    if (vault.current == null && !vault.hasProjectFiles) {
      openingError = null;
    }
    redraw(() {});
    message(t('Projekt „$title“ byl smazán.', 'Project “$title” was deleted.'));
  }

  String counts(Atlas a) {
    // Match Vault.open without modifying the data about to be imported.
    final preview = Atlas.read(a.toJson())..reconcileParentLinks();
    final events = a.people.values.fold<int>(0, (n, p) => n + p.events.length);
    return [
      '${t("Osoby", "People")}: ${a.people.length}   ·   ${t("Rodiny", "Families")}: ${preview.families.length}   ·   ${t("Události", "Events")}: $events',
      '${t("Prameny", "Sources")}: ${a.sources.length}   ·   ${t("Citace", "Citations")}: ${a.citations.length}',
      '${t("Zápisy v deníku", "Research entries")}: ${a.journal.length}   ·   ${t("Přílohy", "Media")}: ${a.allFiles.length}',
    ].join('\n');
  }

  Future<void> importFile(String mode) async {
    // Mobile providers can omit genealogy formats from extension filters.
    // Validate the selected name and contents below.
    final picked = await FilePicker.platform.pickFiles(
      withData: false,
      type: _isMobile ? FileType.any : FileType.custom,
      allowedExtensions: _isMobile
          ? null
          : mode == 'native'
          ? ['json']
          : ['ged', 'gdz', 'gedzip', 'zip'],
    );
    if (picked == null) return;
    final inputs = [...picked.files];
    final Transfer? result;
    try {
      if (!mounted) return;
      result = await _readImport(mode, inputs);
    } finally {
      if (Platform.isAndroid) {
        for (final item in inputs) {
          final file = item.path;
          if (file != null) await _discardPickerCopy(File(file));
        }
      }
    }
    if (result case final Transfer preview) {
      await confirmImport(preview, () => vault.create(preview));
    }
  }

  Future<Transfer?> _readImport(String mode, List<PlatformFile> inputs) async {
    final item = inputs.single;
    if (mode == 'native' && !item.name.toLowerCase().endsWith('.json') ||
        mode == 'ged' &&
            !item.name.toLowerCase().endsWith('.ged') &&
            !isGedZipName(item.name)) {
      throw FormatException(t('Nesprávný typ souboru', 'Unexpected file type'));
    }
    final bytes = await _readPickedFile(item);
    var result = readExchange(bytes, item.name);
    if (mode == 'ged' &&
        item.name.toLowerCase().endsWith('.ged') &&
        result.warnings.keys.any((key) => key.startsWith('FILE · ')) &&
        mounted) {
      final choice = await choose(
        context,
        t,
        t('Odkazy na externí přílohy', 'External media references'),
        {
          'files': t('Vybrat odpovídající soubory', 'Select matching files'),
          'continue': t(
            'Pokračovat bez příloh',
            'Continue without attachments',
          ),
        },
      );
      if (choice == null) return null;
      if (choice == 'files') {
        final selected = await FilePicker.platform.pickFiles(
          allowMultiple: true,
          withData: false,
        );
        if (selected == null) return null;
        inputs.addAll(selected.files);
        final paths = result.warnings.keys
            .where((s) => s.startsWith('FILE · '))
            .map((s) => s.substring('FILE · '.length));
        final matches = gedSidecarCandidates(paths, [
          for (final file in selected.files) file.name,
        ], legacy: result.format == 'GEDCOM 5.5.1');
        final uses = <int, int>{};
        for (final index in matches.values.expand((indices) => indices)) {
          uses[index] = (uses[index] ?? 0) + 1;
        }
        final mapped = <String, Uint8List>{};
        for (final entry in matches.entries) {
          final options = entry.value;
          var index = options.first;
          if (options.length > 1 || uses[index]! > 1) {
            if (!mounted) return null;
            final picked = await choose(
              context,
              t,
              '${t("Vyberte přílohu pro", "Choose a file for")} ${entry.key}',
              {
                for (final i in options)
                  '$i':
                      '${i + 1}. ${selected.files[i].path ?? selected.files[i].name} · ${selected.files[i].size} B',
                'skip': t('Vynechat přílohu', 'Skip this attachment'),
              },
            );
            if (picked == null) return null;
            if (picked == 'skip') continue;
            index = int.parse(picked);
          }
          mapped[entry.key] = await _readPickedFile(selected.files[index]);
        }
        result = readExchange(
          bytes,
          item.name,
          sidecars: mapped,
          sidecarsByReference: true,
        );
      }
    }
    return result;
  }

  Future<void> restoreBackup() async {
    if (restoring.value) return;
    restoring.value = true;
    PreparedRestore? prepared;
    File? input;
    try {
      try {
        final selected = await FilePicker.platform.pickFiles(
          withData: false,
          type: _isMobile ? FileType.any : FileType.custom,
          allowedExtensions: _isMobile ? null : ['atlas', 'zip'],
        );
        if (selected == null) return;
        final name = selected.files.single.path;
        if (name == null) {
          throw FormatException(t('Soubor nelze otevřít', 'Cannot open file'));
        }
        input = File(name);
        if (!mounted) return;
        prepared = await vault.prepareRestore(input);
      } finally {
        if (mounted) restoring.value = false;
        if (_isMobile && input != null) await _discardPickerCopy(input);
      }
      if (mounted) await confirmImport(prepared.preview, prepared.commit);
    } finally {
      prepared?.dispose();
    }
  }

  // file_picker imports a copy into the app's cache on mobile. Never remove
  // a desktop selection, the user's original, or other picker sessions.
  Future<void> _discardPickerCopy(File input) async {
    try {
      final parent = await input.parent.resolveSymbolicLinks();
      if (Platform.isAndroid) {
        final cache = await (await getTemporaryDirectory())
            .resolveSymbolicLinks();
        if (path.dirname(parent) != path.join(cache, 'file_picker') ||
            int.tryParse(path.basename(parent)) == null) {
          return;
        }
      } else if (Platform.isIOS) {
        if (parent != await Directory.systemTemp.resolveSymbolicLinks()) return;
      } else {
        return;
      }
      await input.delete();
      if (Platform.isAndroid) await input.parent.delete();
    } on FileSystemException {
      // The OS or the picker may already have cleared its cache.
    }
  }

  Future<void> confirmImport(Transfer result, String Function() create) async {
    final report = [
      result.format,
      result.atlas.title,
      counts(result.atlas),
      if (result.warnings.isNotEmpty)
        '\n${t("Nepřevedené položky a chybějící média", "Unmapped fields and missing media")}\n${result.warnings.entries.map((e) => "${e.key} × ${e.value}").join("\n")}',
    ].join('\n');
    if (!mounted ||
        !await confirm(
          context,
          t,
          t('Náhled přenosu', 'Transfer preview'),
          report,
          action: t('Vytvořit nový projekt', 'Create new project'),
        )) {
      return;
    }
    if (!mounted) return;
    switchProject(create());
    if (!mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Projekt byl přenesen', 'Project imported')),
        content: SingleChildScrollView(child: SelectableText(report)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('OK')),
        ],
      ),
    );
  }

  Future<void> exportTreePdf() async {
    if (exportingTreePdf || data.people.isEmpty) return;
    final snapshot = data, project = vault.current;
    void checkProject() {
      if (project != vault.current) throw StaleProjectEdit();
      vault.checkRevision(snapshot.revision);
    }

    redraw(() => exportingTreePdf = true);
    try {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final bytes = await buildWholeTreePdf(snapshot);
      if (!mounted) return;
      checkProject();
      final dest = await saveBytes(
        '${safeName(snapshot.title)}.pdf',
        bytes,
        allowedExtensions: ['pdf'],
        beforeWrite: checkProject,
      );
      if (mounted && dest != null) {
        message(t('PDF uloženo', 'PDF saved'));
      }
    } on StaleProjectEdit {
      showStaleExport();
    } finally {
      if (mounted) redraw(() => exportingTreePdf = false);
    }
  }

  void showStaleExport() => message(
    t(
      'Projekt se mezitím změnil. Spusťte export znovu.',
      'The project changed. Start the export again.',
    ),
  );

  Future<void> exportFile(String mode) async {
    final backup = mode == 'backup', zipped = mode == 'gdz';
    if (backup && backingUp.value) return;
    final revision = data.revision, project = vault.current;
    final title = safeName(data.title);
    void checkProject() {
      if (project != vault.current) throw StaleProjectEdit();
      vault.checkRevision(revision);
    }

    if (backup) backingUp.value = true;
    try {
      if (backup) {
        final file = await vault.backupInBackground(revision);
        try {
          if (!mounted) return;
          checkProject();
          if (_isMobile) {
            const channel = MethodChannel('cz.rodinnyatlas/backup');
            final saved = await channel.invokeMethod<bool>('saveBackup', {
              'path': file.path,
              'name': path.basename(file.path),
            });
            if (saved != true) return;
          } else {
            const extensions = ['atlas'];
            final selected = await FilePicker.platform.saveFile(
              fileName: '$title.atlas',
              type: FileType.custom,
              allowedExtensions: extensions,
            );
            if (selected == null || !mounted) return;
            final dest = desktopExportPath(selected, extensions);
            await vault.writeBackup(
              File(dest),
              file,
              beforeWrite: checkProject,
            );
          }
        } finally {
          vault.discardBackup(file);
        }
      } else {
        final bytes = vault.readAtRevision(
          revision,
          () => writeGed(
            data,
            v7: mode != '551',
            bundle: zipped,
            bytes: vault.bytes,
          ),
        );
        final ext = zipped ? 'gdz' : 'ged';
        final dest = await saveBytes(
          '$title.$ext',
          bytes,
          allowedExtensions: [ext],
          beforeWrite: checkProject,
        );
        if (dest == null) return;
      }
      if (mounted) message(t('Soubor uložen', 'File saved'));
    } on StaleProjectEdit {
      if (mounted) showStaleExport();
    } finally {
      if (backup && mounted) backingUp.value = false;
    }
  }

  Widget projectsPage() => pageList([
    if (openingError != null && vault.current == null)
      Card(
        child: ListTile(
          leading: Icon(
            Icons.warning_amber_rounded,
            color: Theme.of(context).colorScheme.error,
          ),
          title: Text(t('Projekt nelze otevřít', 'Unable to open project')),
          subtitle: SelectableText(openingError!),
        ),
      ),
    section(
      t('Místní projekty', 'Local projects'),
      add: () => guard(createProject),
    ),
    for (final p in vault.listProjects())
      ListTile(
        leading: p.issue == null
            ? Icon(
                p.id == vault.current
                    ? Icons.folder_open
                    : Icons.folder_outlined,
              )
            : Icon(
                p.issue == ProjectIssue.damaged
                    ? Icons.broken_image_outlined
                    : Icons.info_outline,
                color: Theme.of(context).colorScheme.error,
              ),
        title: Text(p.title),
        subtitle: switch (p.issue) {
          ProjectIssue.damaged => Text(
            t('Poškozený soubor projektu', 'Damaged project file'),
          ),
          ProjectIssue.unsupported => Text(
            t(
              'Nepodporovaná verze projektu. Zkuste novější verzi Atlasu.',
              'Unsupported project version. Try a newer version of Atlas.',
            ),
          ),
          ProjectIssue.busy => Text(
            t(
              'Projekt je dočasně uzamčený. Klepnutím zkuste otevření znovu.',
              'Project temporarily locked. Tap to retry.',
            ),
          ),
          ProjectIssue.inaccessible => Text(
            t(
              'Soubor není dostupný. Zkontrolujte oprávnění a zkuste to znovu.',
              'File unavailable. Check access permissions and retry.',
            ),
          ),
          null =>
            p.id == vault.current
                ? Text(t('Otevřený projekt', 'Open project'))
                : null,
        },
        onTap: () => guard(() async => switchProject(p.id)),
        trailing:
            p.issue == ProjectIssue.busy ||
                p.issue == ProjectIssue.inaccessible ||
                (p.issue != null && p.id == vault.current)
            ? null
            : p.id == vault.current
            ? IconButton(
                tooltip: t('Přejmenovat', 'Rename'),
                onPressed: () => guard(renameProject),
                icon: const Icon(Icons.edit_outlined),
              )
            : IconButton(
                tooltip: t(
                  'Smazat projekt „${p.title}“',
                  'Delete project “${p.title}”',
                ),
                color: Theme.of(context).colorScheme.error,
                icon: const Icon(Icons.delete_outline),
                onPressed: () => guard(() => deleteProject(p)),
              ),
      ),
    section(t('Úplná záloha', 'Full backup')),
    if (vault.current != null)
      ValueListenableBuilder<bool>(
        valueListenable: backingUp,
        builder: (_, busy, _) => command(
          Icons.archive_outlined,
          busy
              ? t('Vytvářím zálohu…', 'Creating backup…')
              : t('Zálohovat aktuální projekt', 'Back up current project'),
          () => exportFile('backup'),
          busy: busy,
          subtitle: t(
            'Rodokmen a přílohy v souboru .atlas. Limit rozbalené databáze je 10 GiB.',
            'Tree and attachments in one .atlas file. The uncompressed database limit is 10 GiB.',
          ),
        ),
      ),
    ValueListenableBuilder<bool>(
      valueListenable: restoring,
      builder: (_, busy, _) => command(
        Icons.unarchive_outlined,
        busy
            ? t('Ověřuji zálohu…', 'Checking backup…')
            : t('Obnovit ze zálohy', 'Restore from backup'),
        restoreBackup,
        busy: busy,
        subtitle: t(
          'Po kontrole a potvrzení se vytvoří nový projekt.',
          'Review the backup and confirm to create a new project.',
        ),
      ),
    ),
    section(t('Import z jiného programu', 'Import from another application')),
    command(
      Icons.folder_zip_outlined,
      t('Nativní projekt Strom', 'Native Strom project'),
      () => importFile('native'),
      subtitle: 'Strom JSON v11 · Showcase 3.33.0',
    ),
    command(
      Icons.file_open_outlined,
      t('Importovat GEDCOM nebo GEDZIP', 'Import GEDCOM or GEDZIP'),
      () => importFile('ged'),
      subtitle: 'UTF-8 · 5.5.1 / 7.x · .ged / .gdz / .gdz.zip',
    ),
    if (vault.current != null) ...[
      section(t('Výměna dat', 'Exchange data')),
      command(
        Icons.ios_share,
        t('Exportovat rodokmen', 'Export family tree'),
        () async {
          final choice = await choose(
            context,
            t,
            t('Formát exportu', 'Export format'),
            {
              if (data.people.isNotEmpty && !exportingTreePdf)
                'pdf': t('PDF · celý rodokmen', 'PDF · whole tree'),
              'gdz': t('GEDZIP 7 s přílohami', 'GEDZIP 7 with attachments'),
              '7': 'GEDCOM 7 (.ged)',
              '551': 'GEDCOM 5.5.1 (.ged)',
            },
          );
          if (choice == 'pdf') {
            await exportTreePdf();
          } else if (choice != null) {
            await exportFile(choice);
          }
        },
        subtitle: t(
          'GEDZIP přibalí soubory z Pramenů. Samostatné citace používají rozšíření Atlasu. Deník a jeho přílohy přenese pouze záloha .atlas.',
          'GEDZIP includes files from Sources. Standalone citations use an Atlas extension. Only an .atlas backup includes the research log and its files.',
        ),
      ),
    ],
  ]);
  static const secret = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );
  AiProvider get provider =>
      AiProvider.values
          .where((p) => p.name == vault.pref('ai.provider'))
          .firstOrNull ??
      AiProvider.gemini;
  String get model =>
      vault.pref('${provider.name}.model') ?? provider.defaultModel;
  String get baseUrl => provider == AiProvider.custom
      ? vault.pref('custom.base') ?? ''
      : provider.url;
  String aiLabel(AiProvider p) => p == AiProvider.custom
      ? t(
          'Vlastní server (OpenAI kompatibilní)',
          'Custom server (OpenAI compatible)',
        )
      : p.label;
  String get scanLabel =>
      t('Přečíst doklad pomocí AI', 'Read a document with AI');

  Future<void> selectProvider() async {
    final id = await choose(context, t, t('Poskytovatel AI', 'AI provider'), {
      for (final p in AiProvider.values) p.name: aiLabel(p),
    });
    if (id == null || !mounted) return;
    vault.setPref('ai.provider', id);
    redraw(() {});
    if (provider == AiProvider.custom && baseUrl.isEmpty) await editModel();
  }

  Future<void> editModel() async {
    final p = provider, custom = p == AiProvider.custom;
    final r = await editForm(
      context,
      t,
      aiLabel(p),
      [
        if (custom)
          Field(
            'base',
            t('Základní adresa API', 'API base URL'),
            initial: baseUrl,
            required: true,
          ),
        Field(
          'model',
          t('Název modelu', 'Model name'),
          initial: model,
          required: true,
        ),
      ],
      description: custom
          ? t(
              'Zadejte důvěryhodnou adresu HTTPS včetně cesty API, např. https://server.cz/v1. Pro místní server lze použít i http://localhost:11434/v1. Atlas připojí /chat/completions. Podpora obrázků a PDF záleží na serveru i modelu. Po změně adresy se klíč nepřenáší.',
              'Enter a trusted HTTPS base URL including the API path, such as https://example.org/v1. Local servers may use http://localhost:11434/v1. Atlas appends /chat/completions. Image and PDF support depends on the server and model. A different address uses a separate key.',
            )
          : t(
              'Pro čtení dokladů vyberte model s podporou obrázků nebo PDF.',
              'Use a model with image or PDF support to read documents.',
            ),
      validate: (values) {
        if (custom && aiBaseUrl(values['base']!) == null) {
          return t(
            'Zkontrolujte adresu API bez přihlašovacích údajů a parametrů.',
            'Check the base URL. Omit credentials and query parameters.',
          );
        }
        if (!validAiModel(p, values['model']!)) {
          return t('Zkontrolujte identifikátor modelu.', 'Check the model ID.');
        }
        return null;
      },
    );
    if (r == null || !mounted) return;
    if (custom) vault.setPref('custom.base', aiBaseUrl(r['base']!)!);
    vault.setPref('${p.name}.model', r['model']!);
    redraw(() {});
  }

  Future<void> editKey({bool remove = false}) async {
    final p = provider, base = baseUrl;
    if (p == AiProvider.custom && aiBaseUrl(base) == null) {
      await editModel();
      return;
    }
    final title = p == AiProvider.custom ? base : p.label;
    final slot = p.keySlot(base);
    if (remove) {
      if (!await confirm(
        context,
        t,
        t('Odebrat klíč?', 'Remove key?'),
        title,
        action: t('Odebrat', 'Remove'),
      )) {
        return;
      }
      await secret.delete(key: slot);
      message(t('Klíč odebrán', 'Key removed'));
      return;
    }
    final r = await editForm(
      context,
      t,
      title,
      [Field('key', 'API key', required: true, secret: true)],
      validate: (v) => RegExp(r'[^\x21-\x7e]').hasMatch(v['key']!)
          ? t('Zkontrolujte formát klíče.', 'Check the key format.')
          : null,
      description: t(
        'Klíč patří pouze k tomuto poskytovateli. Uloží se do chráněného úložiště zařízení.',
        'This key is specific to this provider and is saved in secure storage on this device.',
      ),
    );
    if (r == null) return;
    await secret.write(key: slot, value: r['key']);
    message(
      t('Klíč uložen do chráněného úložiště', 'Key saved to secure storage'),
    );
  }

  Future<AtlasAssistant?> connector() async {
    final p = provider, base = baseUrl, selected = model;
    if (!validAiModel(p, selected) || aiBaseUrl(base) == null) {
      await editModel();
      return null;
    }
    final key = await secret.read(key: p.keySlot(base)) ?? '';
    if (key.isEmpty && p != AiProvider.custom) {
      if (!mounted) return null;
      if (await confirm(
            context,
            t,
            t('Nastavte si AI', 'Set up AI'),
            t(
              'Pro ${p.label} potřebujete vlastní API klíč. V Nastavení můžete také vybrat jiného poskytovatele a model.',
              'You need your own API key for ${p.label}. You can also select a different provider and model in Settings.',
            ),
            action: t('Nastavení', 'Settings'),
          ) &&
          mounted) {
        view(6);
      }
      return null;
    }
    return AtlasAssistant(p, key, selected, base: base);
  }

  String assistantError(Object error) {
    if (error is FormatException) return error.message;
    if (error is TimeoutException) {
      return t(
        'Čas pro odpověď vypršel. Zkuste to znovu s menším dokladem.',
        'The request timed out. Try again with a smaller document.',
      );
    }
    if (error is HttpException) {
      final reason = switch (error.message.split(' ').last) {
        '401' || '403' => t(
          'Zkontrolujte API klíč a přístup k modelu.',
          'Check your API key and model access.',
        ),
        '404' => t(
          'Ověřte adresu API a název modelu.',
          'Check the API address and model name.',
        ),
        '429' => t(
          'Poskytovatel hlásí vyčerpaný limit.',
          'The provider reports a rate or usage limit.',
        ),
        '400' || '413' || '422' => t(
          'Ověřte model, podporu formátu a velikost vstupu.',
          'Check the model, format support and input size.',
        ),
        _ => t(
          'Ověřte připojení a dostupnost služby.',
          'Check your connection and service availability.',
        ),
      };
      return '${error.message} · $reason';
    }
    return t(
      'Odpověď se nepodařilo zpracovat.',
      'Could not process the response.',
    );
  }

  Future<void> testAssistant() async {
    final ai = await connector();
    if (ai == null) return;
    try {
      await ai.test();
      message(
        '${t('Připojení ověřeno', 'Connection confirmed')} · ${ai.model}',
      );
    } catch (error) {
      message(assistantError(error));
    }
  }

  Future<void> translate() async {
    final projectId = vault.current, projectTitle = data.title;
    if (projectId == null) {
      message(t('Nejdřív otevřete projekt.', 'Open a project first.'));
      return;
    }
    final english = widget.en;
    final ai = await connector();
    if (ai == null || !mounted) return;
    final r = await editForm(
      context,
      t,
      t('Překlad zápisu', 'Translate a record'),
      [
        Field(
          'text',
          t('Vybraný text zápisu', 'Selected record text'),
          required: true,
          lines: 6,
        ),
      ],
    );
    if (r == null || !mounted) return;
    if (!await confirm(
      context,
      t,
      t('Odeslat vybraný text?', 'Send selected text?'),
      '${ai.label} · ${ai.model}\n\n${r['text']}',
      action: t('Odeslat', 'Send'),
    )) {
      return;
    }
    final String result;
    try {
      result = await ai.translate(r['text']!, english);
    } catch (error) {
      message(assistantError(error));
      return;
    }
    if (!mounted) return;
    await editForm(
      context,
      t,
      t('Porovnat s originálem', 'Compare with original'),
      [
        Field(
          'note',
          t('Upravit návrh překladu', 'Edit suggested translation'),
          initial: result,
          lines: 5,
        ),
        Field(
          'title',
          t('Název nálezu', 'Finding title'),
          initial: t('Překlad zápisu', 'Record translation'),
          required: true,
        ),
      ],
      description:
          '${t("Uložit do projektu", "Save to project")} · $projectTitle\n\n${r['text']}',
      action: t('Uložit k ověření', 'Save for review'),
      save: (draft) {
        final entry = {
          'id': newId(),
          ...draft,
          'note': '${r['text']}\n\n${draft['note']}',
          'status': 'pending',
          'date': DateTime.now().toIso8601String().substring(0, 10),
          'person': '',
        };
        if (vault.current == projectId) {
          commit((a) => a.journal.add(entry));
        } else {
          vault.appendJournalEntry(projectId, entry);
          message(
            t(
              'Překlad uložen do projektu $projectTitle.',
              'Translation saved to $projectTitle.',
            ),
          );
        }
      },
    );
  }

  Widget _settingChoice(
    IconData icon,
    String label,
    String preference,
    String value,
    Map<String, String> options,
  ) => LayoutBuilder(
    builder: (context, bounds) {
      final stacked =
          bounds.maxWidth < 100 + MediaQuery.textScalerOf(context).scale(320);
      final dropdown = DropdownButton<String>(
        value: value,
        isExpanded: stacked,
        itemHeight: stacked ? null : kMinInteractiveDimension,
        items: [
          for (final e in options.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) => widget.configure(preference, v!),
      );
      return ListTile(
        leading: Icon(icon),
        title: Text(label),
        subtitle: stacked ? dropdown : null,
        trailing: stacked ? null : dropdown,
      );
    },
  );

  Widget settingsPage() => pageList([
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(t('Prostředí', 'Appearance')),
        _settingChoice(
          Icons.language,
          t('Jazyk', 'Language'),
          'locale',
          widget.en ? 'en' : 'cs',
          const {'cs': 'Čeština', 'en': 'English'},
        ),
        _settingChoice(
          Icons.contrast,
          t('Vzhled', 'Theme'),
          'theme',
          widget.theme,
          {
            'system': t('Podle systému', 'System'),
            'light': t('Světlý', 'Light'),
            'dark': t('Tmavý', 'Dark'),
          },
        ),
        section(t('Volitelná asistence', 'Optional assistant')),
        command(
          Icons.auto_awesome_outlined,
          t('Poskytovatel AI', 'AI provider'),
          selectProvider,
          subtitle: aiLabel(provider),
        ),
        command(
          Icons.tune,
          t('Vybrat model', 'Choose model'),
          editModel,
          subtitle: [
            if (provider == AiProvider.custom && baseUrl.isNotEmpty) baseUrl,
            model.isEmpty
                ? t(
                    'Zadejte adresu API a název modelu',
                    'Enter the API base URL and model name',
                  )
                : model,
          ].join(' · '),
        ),
        command(
          Icons.key,
          t('Vložit nebo změnit API klíč', 'Set or replace API key'),
          editKey,
          subtitle: provider == AiProvider.custom
              ? t(
                  'Volitelné, pokud server nevyžaduje klíč.',
                  'Optional for servers that do not require a key.',
                )
              : t(
                  'Každá služba má vlastní klíč. Použití API může být zpoplatněné.',
                  'Each provider uses its own key. API usage may incur charges.',
                ),
        ),
        command(
          Icons.link,
          t('Otestovat připojení', 'Test connection'),
          testAssistant,
        ),
        command(
          Icons.key_off,
          t('Odebrat klíč', 'Remove key'),
          () => editKey(remove: true),
        ),
        if (vault.current != null)
          command(
            Icons.document_scanner_outlined,
            scanLabel,
            readRecord,
            subtitle: t(
              'Po potvrzení se odešle jen vybraný doklad. Osoby se porovnají s rodokmenem v zařízení.',
              'Only the confirmed document is sent. People are matched against your tree on this device.',
            ),
          ),
        command(
          Icons.translate,
          t('Přeložit vybraný zápis', 'Translate selected record'),
          translate,
        ),
        section(t('O aplikaci', 'About')),
        LayoutBuilder(
          builder: (context, bounds) {
            final name = t('Rodinný atlas', 'Family Atlas');
            final stacked =
                bounds.maxWidth <
                110 + MediaQuery.textScalerOf(context).scale(220);
            final licenses = TextButton(
              onPressed: () => showLicensePage(
                context: context,
                applicationName: name,
                applicationVersion: appVersion,
                applicationIcon: const _AtlasLogo(88),
              ),
              child: Text(t('Licence', 'Licenses')),
            );
            return ListTile(
              leading: const _AtlasLogo(48),
              title: Text(name),
              subtitle: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [const Text(appVersion), licenses],
                    )
                  : const Text(appVersion),
              trailing: stacked ? null : licenses,
            );
          },
        ),
        command(
          Icons.auto_stories_outlined,
          t('Popis funkcí', 'Feature guide'),
          () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => FeatureGuide(en: widget.en)),
          ),
        ),
        ListTile(
          title: Text(t('Autor', 'Author')),
          subtitle: SelectableText(
            appAuthor.replaceFirst('jiriproucil', 'Jiří Proučil'),
          ),
        ),
      ],
    ),
  ]);
}
