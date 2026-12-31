part of 'main.dart';

enum _FileFilter { all, person, source, unassigned }

extension _Media on _HomeState {
  Json mediaById(String id) => data.media.firstWhere((m) => m['id'] == id);

  Map<String, List<Person>> mediaOwners() {
    final owners = <String, List<Person>>{};
    for (final p in data.people.values) {
      for (final id in p.media.toSet()) {
        (owners[id] ??= []).add(p);
      }
    }
    return owners;
  }

  Map<String, List<String>> mediaSources() {
    final sources = <String, List<String>>{};
    final titles = <String, String>{};
    for (final source in data.sources) {
      final label = sourceLabel(source);
      titles[source['id']] = label;
      for (final id in strings(source['media']).toSet()) {
        (sources[id] ??= []).add(label);
      }
    }
    for (final c in data.citations) {
      for (final id in strings(c['media']).toSet()) {
        (sources[id] ??= []).add(
          [
            titles[c['source']],
            c['page'],
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        );
      }
    }
    return sources;
  }

  String mediaDetails(Json file, List<Person> people, List<String> sources) => [
    if ((file['caption'] ?? '') != '') file['caption'],
    if (people.isNotEmpty) people.map((p) => p.name).join(', '),
    if (sources.isNotEmpty) sources.join(', '),
    if (people.isEmpty && sources.isEmpty) t('Nepřiřazeno', 'Unassigned'),
  ].join('\n');

  String deleteMediaWarning(int links, int citations) =>
      '${t("Počet osob", "People")}: $links · ${t("Prameny a citace", "Sources and citations")}: $citations\n'
      '${t("Soubor se trvale smaže z Pramenů i ze všech uvedených vazeb. Originál na zařízení a samostatné přílohy v deníku zůstanou zachované.", "This permanently deletes the file from Sources and removes all its links. The original on your device and separate research log attachments are unchanged.")}';

  Future<void> attach({String? citation}) async {
    final project = vault.current;
    final linked = citation == null
        ? null
        : strings(
            data.citations.firstWhere((c) => c['id'] == citation)['media'],
          ).toSet();
    final canReuse =
        linked != null && data.media.any((m) => !linked.contains(m['id']));
    final kind = canReuse || _isMobile
        ? await choose(context, t, t('Přidat soubor', 'Add file'), {
            'file': t('Vybrat nový soubor', 'Choose a new file'),
            if (canReuse)
              'existing': t('Vybrat z Pramenů', 'Choose from Sources'),
            if (_isMobile) 'camera': t('Vyfotit', 'Take a photo'),
          })
        : 'file';
    if (kind == null || !mounted || project != vault.current) return;
    if (kind == 'existing') {
      await chooseExistingMedia(linked!, citation: citation);
      return;
    }
    await uploadMedia(citation: citation, camera: kind == 'camera');
  }

  Future<void> chooseExistingMedia(
    Set<String> linked, {
    String? person,
    String? citation,
  }) async {
    final project = vault.current;
    final owners = mediaOwners(), sources = mediaSources();
    final existing = {
      for (final m in data.media.reversed)
        if (!linked.contains(m['id']))
          m['id'] as String:
              "${m['name']}\n${mediaDetails(m, owners[m['id']] ?? [], sources[m['id']] ?? [])}",
    };
    final id = await choose(
      context,
      t,
      t('Soubory v Pramenech', 'Files in Sources'),
      existing,
      search: true,
    );
    if (id == null || !mounted || project != vault.current) return;
    await editMedia(mediaById(id), person: person, citation: citation);
  }

  Future<void> uploadMedia({
    String? person,
    String? citation,
    bool camera = false,
  }) async {
    final project = vault.current;
    final transfer = await pickAttachment(camera: camera);
    if (transfer == null || !mounted || project != vault.current) return;
    final file = transfer.atlas.media.single;
    final duplicate = data.media
        .where((m) => m['hash'] == file['hash'])
        .firstOrNull;
    await editMedia(
      duplicate ?? file,
      person: person,
      citation: citation,
      // The persisted bytes may be damaged even if the stored hash matches.
      blobs: transfer.blobs,
      duplicate: duplicate != null,
    );
  }

  Future<Uint8List> _readPickedFile(PlatformFile item) async {
    final path = item.path;
    final bytes =
        item.bytes ?? (path == null ? null : await File(path).readAsBytes());
    // The picker reports size 0 for both an empty file and an unknown size.
    if (bytes == null || item.size > 0 && bytes.length != item.size) {
      throw FormatException(
        t('Soubor nelze celý přečíst.', 'Could not read the entire file.'),
      );
    }
    return bytes;
  }

  Future<Transfer?> pickAttachment({
    bool camera = false,
    bool imageOnly = false,
    bool recordOnly = false,
  }) async {
    final Uint8List bytes;
    final String name;
    if (camera) {
      final photo = await ImagePicker().pickImage(source: ImageSource.camera);
      if (photo == null) return null;
      if (recordOnly && await photo.length() > maxRecordBytes) {
        throw FormatException(recordSizeError);
      }
      bytes = await photo.readAsBytes();
      name = photo.name;
    } else {
      // Android already caches a copy. Reading the path in Dart avoids
      // allocating another full copy in the picker and its platform channel.
      final picked = await FilePicker.platform.pickFiles(
        type: imageOnly
            ? FileType.image
            : recordOnly
            ? FileType.custom
            : FileType.any,
        allowedExtensions: recordOnly
            ? ['jpg', 'jpeg', 'png', 'webp', 'pdf']
            : null,
        withData: !Platform.isAndroid && !recordOnly,
      );
      if (picked == null) return null;
      final item = picked.files.single;
      try {
        if (recordOnly &&
            (item.size > maxRecordBytes ||
                (item.path != null &&
                    await File(item.path!).length() > maxRecordBytes))) {
          throw FormatException(recordSizeError);
        }
        bytes = await _readPickedFile(item);
      } finally {
        final path = item.path;
        if (Platform.isAndroid && path != null) {
          await _discardPickerCopy(File(path));
        }
      }
      name = item.name;
    }
    return Transfer(Atlas(''), '')..attach(name, bytes);
  }

  Future<void> editMedia(
    Json file, {
    String? person,
    String? citation,
    Map<String, Uint8List> blobs = const {},
    bool duplicate = false,
  }) async {
    final id = file['id'] as String;
    final selected = {
      for (final p in data.people.values)
        if (p.media.contains(id)) p.id,
      ?person,
    };
    final editing = data;
    await showDialog<({Set<String> people, String caption})>(
      context: context,
      builder: (_) => _MediaDialog(
        t: t,
        file: file,
        people: data.people.values.toList(),
        selected: selected,
        requiredPerson: person,
        duplicate: duplicate,
        citation: citation == null
            ? null
            : citationName(
                data.citations.firstWhere((c) => c['id'] == citation),
              ),
        save: (people, caption) {
          if (!mounted || !identical(editing, data)) throw StaleProjectEdit();
          commit((a) {
            if (blobs.isNotEmpty && !duplicate) a.media.add({...file});
            final record = a.media.firstWhere((m) => m['id'] == id);
            if (caption.isEmpty) {
              record.remove('caption');
            } else {
              record['caption'] = caption;
            }
            a.setMediaPeople(id, people);
            if (citation != null) {
              final c = a.citations.firstWhere((e) => e['id'] == citation);
              c['media'] = {...strings(c['media']), id}.toList();
            }
          }, blobs);
        },
      ),
    );
  }

  Widget mediaLibrary() {
    final owners = mediaOwners(), sources = mediaSources();
    final term = fold(query.trim());
    final files = data.media.reversed.where((m) {
      final id = m['id'];
      final hasPerson = owners.containsKey(id);
      final hasSource = sources.containsKey(id);
      final included = switch (fileFilter) {
        _FileFilter.all => true,
        _FileFilter.person => hasPerson,
        _FileFilter.source => hasSource,
        _FileFilter.unassigned => !hasPerson && !hasSource,
      };
      if (!included) return false;
      if (term.isEmpty) return true;
      return fold(
        [
          m['name'],
          m['caption'] ?? '',
          for (final p in owners[id] ?? const <Person>[]) p.pickerLabel,
          ...?sources[id],
        ].join(' '),
      ).contains(term);
    }).toList();
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          children: [
            libraryToolbar(
              searchLabel: t(
                'Soubor, popis, osoba nebo pramen',
                'File, description, person or source',
              ),
              searchText: query,
              onSearch: (v) => redraw(() => query = v),
              addLabel: t('Přidat soubor', 'Add file'),
              add: () => guard(attach),
              scan: true,
            ),
            if (data.media.isNotEmpty && !compactSearch)
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 6,
                      children: [
                        for (final filter in _FileFilter.values)
                          ChoiceChip(
                            label: Text(switch (filter) {
                              _FileFilter.all => t('Všechny', 'All'),
                              _FileFilter.person => t('U osob', 'People'),
                              _FileFilter.source => t(
                                'U pramenů',
                                'Sources and citations',
                              ),
                              _FileFilter.unassigned => t(
                                'Nepřiřazené',
                                'Unassigned files',
                              ),
                            }),
                            selected: filter == fileFilter,
                            onSelected: (_) =>
                                redraw(() => fileFilter = filter),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Expanded(
              child: files.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            data.media.isEmpty
                                ? t(
                                    'Přidejte třeba sken matriky nebo rodinnou fotografii. Osoby můžete vybrat hned nebo později.',
                                    'Add a register scan or family photo. You can link people now or later.',
                                  )
                                : t(
                                    'Výběru neodpovídá žádný soubor.',
                                    'No files match this selection.',
                                  ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                      itemCount: files.length,
                      itemBuilder: (_, i) {
                        final m = files[i], id = m['id'];
                        return Card(
                          child: mediaTile(
                            m,
                            guard,
                            open: () => openFileRecord(m, files),
                            owners: owners[id] ?? [],
                            sources: sources[id] ?? [],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget mediaTile(
    Json m,
    Future<void> Function(Future<void> Function()) run, {
    required Future<void> Function() open,
    String? person,
    String? source,
    List<Person>? owners,
    List<String>? sources,
  }) {
    final id = m['id'] as String, name = m['name'] as String;
    owners ??= data.people.values.where((p) => p.media.contains(id)).toList();
    sources ??= mediaSources()[id] ?? [];
    final details = mediaDetails(
      m,
      owners.where((p) => p.id != person).toList(),
      sources,
    );
    final links = owners.length, citations = sources.length;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: Icon(
        hasImagePreview(name)
            ? Icons.image_outlined
            : Icons.insert_drive_file_outlined,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: person != null && links == 1 && citations == 0
          ? (m['caption'] == null ? null : Text(m['caption']))
          : Text(details, maxLines: 4, overflow: TextOverflow.ellipsis),
      onTap: () => run(open),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: t('Přiřadit osoby', 'Link people'),
            onPressed: () => run(() => editMedia(m)),
            icon: const Icon(Icons.group_add_outlined),
          ),
          if (person != null)
            IconButton(
              tooltip: t('Odebrat z karty osoby', 'Remove from profile'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () =>
                  run(() => removePersonMedia(context, person, id)),
            )
          else if (source != null)
            IconButton(
              tooltip: t('Odpojit od pramene', 'Unlink from source'),
              icon: const Icon(Icons.link_off),
              onPressed: () => run(() async {
                if (!await confirm(
                      context,
                      t,
                      t('Odpojit od pramene?', 'Unlink from source?'),
                      '$name\n\n${t("Soubor zůstane v seznamu souborů i u osob.", "The file stays in Files and on linked profiles.")}',
                      action: t('Odpojit', 'Unlink'),
                    ) ||
                    !mounted) {
                  return;
                }
                commit((a) {
                  final s = a.sources.firstWhere((s) => s['id'] == source);
                  s['media'] = strings(s['media'])
                    ..removeWhere((mid) => mid == id);
                });
              }),
            )
          else
            PopupMenuButton<String>(
              tooltip: t('Možnosti souboru', 'File options'),
              itemBuilder: (_) => [
                if (_scanFileName(name))
                  PopupMenuItem(value: 'scan', child: Text(scanLabel)),
                PopupMenuItem(
                  value: 'save',
                  child: Text(t('Uložit kopii', 'Save a copy')),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(t('Smazat z projektu', 'Delete from project')),
                ),
              ],
              onSelected: (action) => run(() async {
                if (action == 'scan') {
                  await readRecord(fileId: id);
                  return;
                }
                if (action == 'save') {
                  await saveBytes(safeName(name), vault.bytes(m['hash']));
                  return;
                }
                final ok = await confirm(
                  context,
                  t,
                  t('Smazat soubor z projektu?', 'Delete file from project?'),
                  '$name\n\n${deleteMediaWarning(links, citations)}',
                  action: t('Smazat', 'Delete'),
                );
                if (ok && mounted) commit((a) => a.deleteMedia(id));
              }),
            ),
        ],
      ),
    );
  }
}

class _MediaDialog extends StatefulWidget {
  const _MediaDialog({
    required this.t,
    required this.file,
    required this.people,
    required this.selected,
    required this.duplicate,
    required this.citation,
    this.requiredPerson,
    this.staged = false,
    this.save,
  }) : assert(staged == (save == null));
  final void Function(Set<String> people, String caption)? save;
  final Tr t;
  final Json file;
  final List<Person> people;
  final Set<String> selected;
  final bool duplicate, staged;
  final String? citation;
  final String? requiredPerson;

  @override
  State<_MediaDialog> createState() => _MediaDialogState();
}

class _MediaDialogState extends State<_MediaDialog> {
  late String caption = widget.file['caption'] ?? '';
  String? error;
  final searchField = TextEditingController();
  // The dialog builder may run again on resize or keyboard changes. Keep
  // staged links here until the user applies or cancels the draft.
  late final selected = {...widget.selected};
  late final people = [...widget.people];

  void _submit() {
    if (ModalRoute.isCurrentOf(context) != true) return;
    final text = trimEditedText(caption, widget.file['caption']);
    try {
      // Staged source attachments are committed with their parent form.
      widget.save?.call(selected, text);
    } on StaleProjectEdit {
      setState(
        () => error = widget.t(
          'Projekt se mezitím změnil. Zkopírujte popis a zkontrolujte přiřazení v aktuálním projektu.',
          'The project changed. Copy your description and check the links in the updated project.',
        ),
      );
      return;
    } catch (e) {
      setState(
        () => error = '${widget.t("Uložení se nezdařilo", "Save failed")} · $e',
      );
      return;
    }
    Navigator.pop(context, (people: selected, caption: text));
  }

  @override
  void dispose() {
    searchField.dispose();
    super.dispose();
  }

  bool selectedOnly = false;
  late final labels = {
    for (final p in people) p.id: fold('${p.pickerLabel} ${p.birthPlace}'),
  };

  @override
  void initState() {
    super.initState();
    people.sort((a, b) {
      if (selected.contains(a.id) != selected.contains(b.id)) {
        return selected.contains(a.id) ? -1 : 1;
      }
      return fold('${a.surname} ${a.given}')
          .compareTo(fold('${b.surname} ${b.given}'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final search = fold(searchField.text.trim());
    final matches = people
        .where(
          (p) =>
              (!selectedOnly || selected.contains(p.id)) &&
              (search.isEmpty || labels[p.id]!.contains(search)),
        )
        .toList();
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: SizedBox(
        width: 530,
        height: 620,
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                itemCount: 1 + (matches.isEmpty ? 1 : matches.length),
                itemBuilder: (_, i) {
                  if (i == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.file['name'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'AtlasSerif',
                            fontSize: 21,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (widget.duplicate)
                          Text(
                            t(
                              'Tento soubor už v projektu je. Můžete upravit jeho přiřazení.',
                              'This file is already in the project. You can update its links.',
                            ),
                          ),
                        if (widget.citation != null)
                          Text(
                            '${t("Citace", "Citation")} · ${widget.citation}',
                          ),
                        const SizedBox(height: 16),
                        TextFormField(
                          initialValue: caption,
                          decoration: InputDecoration(
                            labelText: t(
                              'Popis souboru (nepovinný)',
                              'File description (optional)',
                            ),
                          ),
                          onChanged: (value) => caption = value,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                t('Přiřadit osoby', 'Link people'),
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            FilterChip(
                              label: Text(
                                '${t("Vybrané", "Selected")} (${selected.length})',
                              ),
                              selected: selectedOnly,
                              onSelected: (value) => setState(() {
                                searchField.clear();
                                selectedOnly = value;
                              }),
                            ),
                          ],
                        ),
                        if (selected.isEmpty)
                          Text(
                            t(
                              'Soubor můžete uložit i bez přiřazení k osobě.',
                              'You can save the file without linking anyone.',
                            ),
                          ),
                        const SizedBox(height: 10),
                        if (widget.people.isNotEmpty)
                          TextField(
                            controller: searchField,
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              labelText: t(
                                'Jméno, rok nebo rodiště',
                                'Name, year or birthplace',
                              ),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                      ],
                    );
                  }
                  if (matches.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        t('Žádné osoby k zobrazení.', 'No people to show.'),
                      ),
                    );
                  }
                  final p = matches[i - 1];
                  return CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(p.name),
                    subtitle: Text(
                      [
                        p.years,
                        if (p.maiden.isNotEmpty) p.maiden,
                        if (p.birthPlace.isNotEmpty) p.birthPlace,
                      ].join(' · '),
                    ),
                    value: selected.contains(p.id),
                    onChanged: p.id == widget.requiredPerson
                        ? null
                        : (value) => setState(() {
                            if (value == true) {
                              selected.add(p.id);
                            } else {
                              selected.remove(p.id);
                            }
                          }),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            if (error != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: dialogError(context, error!),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(t('Zrušit', 'Cancel')),
                  ),
                  FilledButton(
                    onPressed: _submit,
                    child: Text(
                      widget.staged
                          ? t('Použít', 'Apply')
                          : t('Uložit', 'Save'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
