part of 'main.dart';

// Nothing from a nested picker is committed before the parent form is saved.
class _RecordFiles {
  _RecordFiles.source(Atlas data, Json? source)
    : journal = false,
      files = [
        for (final id in strings(source?['media']))
          Json.of(data.media.firstWhere((m) => m['id'] == id)),
      ];

  _RecordFiles.journal(Json? entry)
    : journal = true,
      files = records(entry?['files']).map(Json.of).toList();

  final bool journal;
  final List<Json> files;
  final blobs = <String, Uint8List>{};
  final assignments = <String, Set<String>>{};

  void remove(Json file) {
    files.remove(file);
    assignments.remove(file['id']);
    if (!files.any((m) => m['hash'] == file['hash'])) {
      blobs.remove(file['hash']);
    }
  }

  void saveSource(Atlas atlas, Json source) {
    source['media'] = [for (final file in files) file['id']];
    for (final file in files) {
      final id = file['id'] as String;
      final selected = assignments[id];
      if (selected == null) continue;
      final existing = atlas.media.where((m) => m['id'] == id).firstOrNull;
      if (existing == null) {
        atlas.media.add(Json.of(file));
      } else {
        existing.addAll(file);
        if (!file.containsKey('caption')) existing.remove('caption');
      }
      atlas.setMediaPeople(id, selected);
    }
  }
}

extension _RecordFileFields on _HomeState {
  Widget recordFiles(_RecordFiles draft) => StatefulBuilder(
    builder: (ctx, refresh) {
      final t = this.t;
      final owners = mediaOwners();
      Set<String> assigned(Json file) =>
          draft.assignments[file['id']] ??
          {for (final p in owners[file['id']] ?? const <Person>[]) p.id};

      Future<void> configure(
        Json file, {
        bool duplicate = false,
        Uint8List? bytes,
      }) async {
        final result = await showDialog<({Set<String> people, String caption})>(
          context: ctx,
          builder: (_) => _MediaDialog(
            t: t,
            file: file,
            people: data.people.values.toList(),
            selected: {...assigned(file)},
            duplicate: duplicate,
            citation: null,
            staged: true,
          ),
        );
        if (result == null || !ctx.mounted) return;
        refresh(() {
          if (result.caption.isEmpty) {
            file.remove('caption');
          } else {
            file['caption'] = result.caption;
          }
          if (!draft.files.contains(file)) draft.files.add(file);
          if (bytes != null) draft.blobs[file['hash']] = bytes;
          draft.assignments[file['id']] = result.people;
        });
      }

      Future<void> upload({bool camera = false}) async {
        final transfer = await pickAttachment(camera: camera);
        if (transfer == null || !ctx.mounted) return;
        final file = transfer.atlas.media.single;
        final hash = file['hash'] as String;
        final same = draft.files.where((m) => m['hash'] == hash).firstOrNull;
        if (draft.journal) {
          if (same != null) {
            // Keep the verified input for repair when this draft is saved.
            draft.blobs.addAll(transfer.blobs);
            await showDialog<void>(
              context: ctx,
              builder: (d) => AlertDialog(
                content: Text(
                  t(
                    'Tento soubor už je u zápisu.',
                    'This entry already includes this file.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(d),
                    child: Text(t('Zavřít', 'Close')),
                  ),
                ],
              ),
            );
            return;
          }
          refresh(() {
            draft.files.add(file);
            draft.blobs.addAll(transfer.blobs);
          });
          return;
        }
        final existing = data.media.where((m) => m['hash'] == hash).firstOrNull;
        if (same != null || existing != null) {
          await configure(
            same ?? Json.of(existing!),
            duplicate: true,
            bytes: transfer.blobs[hash],
          );
        } else {
          await configure(file, bytes: transfer.blobs[hash]);
        }
      }

      final used = draft.files.map((m) => m['id']).toSet();
      final existing = draft.journal
          ? <String, String>{}
          : {
              for (final m in data.media.reversed)
                if (!used.contains(m['id']))
                  m['id'] as String: [
                    m['name'],
                    m['caption'],
                    for (final p in owners[m['id']] ?? const <Person>[]) p.name,
                  ].whereType<String>().join(' · '),
            };
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('Soubory', 'Files'),
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
            Text(
              draft.journal
                  ? t(
                      'Přílohy patří jen k tomuto zápisu. Najdete je i v přehledu Všechny soubory. V Pramenech ani u osob se nezobrazí.',
                      'Attachments belong to this entry only. You can also view them in All files. They stay out of Sources and profiles.',
                    )
                  : t(
                      'U každého souboru můžete vybrat jednu nebo více osob.',
                      'Each file can be linked to one or more people.',
                    ),
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            for (final file in draft.files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  file['name'],
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: draft.journal
                    ? null
                    : Text(
                        assigned(file).isEmpty
                            ? t('Bez přiřazení', 'No people linked')
                            : assigned(file)
                                  .map((id) => data.people[id]!.name)
                                  .join(', '),
                      ),
                onTap: () => guard(
                  () => openFileRecord(file, draft.files, pending: draft.blobs),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!draft.journal)
                      IconButton(
                        tooltip: t('Přiřadit osoby', 'Link people'),
                        icon: const Icon(Icons.group_add_outlined),
                        onPressed: () => guard(() => configure(file)),
                      ),
                    IconButton(
                      tooltip: t('Odebrat soubor', 'Remove file'),
                      icon: const Icon(Icons.close),
                      onPressed: () => refresh(() => draft.remove(file)),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: () => guard(upload),
                  icon: const Icon(Icons.upload_file),
                  label: Text(t('Nahrát soubor', 'Upload file')),
                ),
                if (_isMobile)
                  IconButton(
                    tooltip: t('Vyfotit', 'Take a photo'),
                    icon: const Icon(Icons.photo_camera_outlined),
                    onPressed: () => guard(() => upload(camera: true)),
                  ),
                if (existing.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => guard(() async {
                      final id = await choose(
                        ctx,
                        t,
                        t('Soubory v Pramenech', 'Files in Sources'),
                        existing,
                        search: true,
                      );
                      if (id != null && ctx.mounted) {
                        await configure(Json.of(mediaById(id)));
                      }
                    }),
                    icon: const Icon(Icons.folder_open),
                    label: Text(t('Vybrat uložený', 'Choose existing')),
                  ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
