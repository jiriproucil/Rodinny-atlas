part of 'main.dart';

enum _Location { all, shared, people, sources, unassigned, journal }

enum _FileKind { all, image, pdf, text, other }

enum _FileOrder { name, reverseName, largest, smallest }

_FileKind _fileKind(String name) {
  // Not every image format (e.g. scanned TIFFs) has an in-app preview.
  const extraImages = {
    '.tif',
    '.tiff',
    '.heic',
    '.heif',
    '.avif',
    '.pcx',
    '.svg',
  };
  if (hasImagePreview(name) ||
      extraImages.contains(path.extension(name).toLowerCase())) {
    return _FileKind.image;
  }
  if (hasPdfPreview(name)) return _FileKind.pdf;
  if (hasTextPreview(name)) return _FileKind.text;
  return _FileKind.other;
}

class _BrowserFile {
  _BrowserFile(this.file, this.size, this.details, this.locations, this.index);

  final Json file;
  final int? size;
  final String details;
  final Set<_Location> locations;
  final int index;
  String get name => file['name'] as String;
  late final kind = _fileKind(name);
  late final sortName = fold(name);
  late final searchable = '$sortName ${fold(details)}';
}

extension _ProjectFiles on _HomeState {
  // Keep the original file records for the viewer. Identical bytes can belong
  // to separate entries, while multiple links to one shared file are one row.
  List<_BrowserFile> projectFiles() {
    final owners = mediaOwners(), sources = mediaSources();
    final sizes = vault.mediaSizes();
    final entries = {
      for (final entry in data.journal)
        for (final file in records(entry['files'])) file['id']: entry,
    };
    final files = <_BrowserFile>[];
    for (final file in data.allFiles) {
      final id = file['id'], entry = entries[id];
      final people = owners[id], refs = sources[id];
      final locations = <_Location>{};
      final details = <String>[];
      if (entry != null) {
        locations.add(_Location.journal);
        details.add(
          [
            t('Deník', 'Research log'),
            journalLabel(entry),
            entry['subject'],
            entry['date'],
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        );
      } else {
        locations.add(_Location.shared);
        if (people != null) {
          locations.add(_Location.people);
          details.add(
            "${t('Osoby', 'People')} · ${people.map((p) => p.pickerLabel).join(', ')}",
          );
        }
        if (refs != null) {
          locations.add(_Location.sources);
          details.add("${t('Prameny', 'Sources')} · ${refs.join(', ')}");
        }
        if (people == null && refs == null) {
          locations.add(_Location.unassigned);
          details.add(t('Nepřiřazeno', 'Unassigned'));
        }
      }
      if ((file['caption'] ?? '') != '') details.add(file['caption']);
      files.add(
        _BrowserFile(
          file,
          sizes[file['hash']],
          details.join('\n'),
          locations,
          files.length,
        ),
      );
    }
    return files;
  }

  Widget saveCopyButton(Json file) => IconButton(
    tooltip: t('Uložit kopii', 'Save a copy'),
    icon: const Icon(Icons.download_outlined),
    onPressed: () => guard(() async {
      await saveBytes(safeName(file['name']), vault.bytes(file['hash']));
    }),
  );

  Widget allFilesPage() => _AllFiles(
    key: ValueKey(vault.current),
    atlas: data,
    searchFocus: fileSearchFocus,
    index: projectFiles,
    compact: compactSearch,
    t: t,
    open: (file, files) => guard(() => openFileRecord(file, files)),
    saveCopy: saveCopyButton,
  );
}

class _AllFiles extends StatefulWidget {
  const _AllFiles({
    super.key,
    required this.atlas,
    required this.searchFocus,
    required this.index,
    required this.compact,
    required this.t,
    required this.open,
    required this.saveCopy,
  });

  final Atlas atlas;
  final FocusNode searchFocus;
  final List<_BrowserFile> Function() index;
  final bool compact;
  final Tr t;
  final void Function(Json, List<Json>) open;
  final Widget Function(Json) saveCopy;

  @override
  State<_AllFiles> createState() => _AllFilesState();
}

class _AllFilesState extends State<_AllFiles> {
  final _search = TextEditingController();
  var _location = _Location.all;
  var _kind = _FileKind.all;
  var _order = _FileOrder.name;
  late List<_BrowserFile> _files = widget.index();
  Tr get t => widget.t;

  @override
  void didUpdateWidget(_AllFiles oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The desktop app can receive a new project revision while browsing.
    if (widget.atlas != oldWidget.atlas) _files = widget.index();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  int _compare(_BrowserFile a, _BrowserFile b) {
    if (_order == _FileOrder.largest || _order == _FileOrder.smallest) {
      if (a.size == null && b.size != null) return 1;
      if (a.size != null && b.size == null) return -1;
      final bySize = (a.size ?? 0).compareTo(b.size ?? 0);
      if (bySize != 0) return _order == _FileOrder.largest ? -bySize : bySize;
    }
    final byName = a.sortName.compareTo(b.sortName);
    if (byName == 0) return a.index.compareTo(b.index);
    return _order == _FileOrder.reverseName ? -byName : byName;
  }

  String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    var value = bytes / 1024;
    var unit = 0;
    const units = ['KiB', 'MiB', 'GiB'];
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final number = value.toStringAsFixed(value < 10 ? 1 : 0);
    return "${number.replaceFirst('.', t(',', '.'))} ${units[unit]}";
  }

  Widget _menu<T extends Enum>({
    required String tooltip,
    required T value,
    required Map<T, String> labels,
    required ValueChanged<T> select,
    String? shortLabel,
    IconData? icon,
    int Function(T)? count,
  }) => PopupMenuButton<T>(
    tooltip: tooltip,
    initialValue: value,
    onSelected: (next) => setState(() => select(next)),
    itemBuilder: (_) => [
      for (final item in labels.entries)
        PopupMenuItem(
          value: item.key,
          child: Text(
            count == null ? item.value : '${item.value} (${count(item.key)})',
          ),
        ),
    ],
    icon: icon == null ? null : Icon(icon),
    child: icon != null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            height: 44,
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    shortLabel ?? labels[value]!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(Icons.expand_more, size: 20),
              ],
            ),
          ),
  );

  Widget _controls() => LayoutBuilder(
    builder: (_, bounds) => Row(
      spacing: 8,
      children: [
        Expanded(
          flex: 5,
          child: _menu(
            tooltip: t('Umístění', 'Location'),
            value: _location,
            shortLabel: bounds.maxWidth >= 500
                ? null
                : switch (_location) {
                    _Location.all => t('Umístění', 'Location'),
                    _Location.shared => t('Mimo deník', 'Shared'),
                    _Location.sources => t('U pramenů', 'Sources'),
                    _Location.unassigned => t('Bez vazeb', 'Unlinked'),
                    _ => null,
                  },
            labels: {
              _Location.all: t('Všechna umístění', 'All locations'),
              _Location.shared: t('Prameny → Soubory', 'Sources → Files'),
              _Location.people: t('U osob', 'People'),
              _Location.sources: t(
                'U pramenů a citací',
                'Sources and citations',
              ),
              _Location.unassigned: t('Nepřiřazené', 'Unassigned files'),
              _Location.journal: t('Deník', 'Research log'),
            },
            select: (next) => _location = next,
            count: (v) => v == _Location.all
                ? _files.length
                : _files.where((f) => f.locations.contains(v)).length,
          ),
        ),
        Expanded(
          flex: 4,
          child: _menu(
            tooltip: t('Typ souboru', 'File type'),
            value: _kind,
            shortLabel: bounds.maxWidth < 500 && _kind == _FileKind.all
                ? t('Typ', 'Type')
                : null,
            labels: {
              _FileKind.all: t('Všechny typy', 'All types'),
              _FileKind.image: t('Obrázky', 'Images'),
              _FileKind.pdf: 'PDF',
              _FileKind.text: t('Texty', 'Text files'),
              _FileKind.other: t('Ostatní', 'Other'),
            },
            select: (next) => _kind = next,
          ),
        ),
        Flexible(
          flex: bounds.maxWidth < 560 ? 0 : 4,
          fit: FlexFit.tight,
          child: _menu(
            tooltip: t('Řazení', 'Sort by'),
            icon: bounds.maxWidth < 560 ? Icons.sort : null,
            value: _order,
            labels: {
              _FileOrder.name: t('Název A–Z', 'Name A–Z'),
              _FileOrder.reverseName: t('Název Z–A', 'Name Z–A'),
              _FileOrder.largest: t('Největší první', 'Largest first'),
              _FileOrder.smallest: t('Nejmenší první', 'Smallest first'),
            },
            select: (next) => _order = next,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final terms = fold(_search.text.trim()).split(RegExp(r'\s+'));
    final results =
        _files
            .where(
              (f) =>
                  (_location == _Location.all ||
                      f.locations.contains(_location)) &&
                  (_kind == _FileKind.all || _kind == f.kind) &&
                  (terms.first.isEmpty || terms.every(f.searchable.contains)),
            )
            .toList()
          ..sort(_compare);
    final gallery = [for (final row in results) row.file];
    final filtered =
        _location != _Location.all ||
        _kind != _FileKind.all ||
        terms.first.isNotEmpty;
    final compact = widget.compact;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, compact ? 3 : 12, 12, 0),
          child: Column(
            children: [
              TextField(
                focusNode: widget.searchFocus,
                controller: _search,
                decoration: InputDecoration(
                  labelText: t('Hledat v souborech', 'Search files'),
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: compact
                      ? IconButton(
                          tooltip: t('Skrýt klávesnici', 'Hide keyboard'),
                          icon: const Icon(Icons.keyboard_hide_outlined),
                          onPressed: () => FocusScope.of(context).unfocus(),
                        )
                      : _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: t('Vymazat hledání', 'Clear search'),
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(_search.clear),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (!compact && _files.isNotEmpty) ...[
                const SizedBox(height: 10),
                _controls(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      filtered
                          ? "${t('Přílohy', 'Attachments')}  ${results.length} / ${_files.length}"
                          : [
                              "${t('Celkem', 'Total')} ${_files.length}",
                              "${t('Prameny', 'Sources')} ${widget.atlas.media.length}",
                              "${t('Deník', 'Research log')} ${_files.length - widget.atlas.media.length}",
                            ].join('   ·   '),
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ),
                ),
              ],
              Expanded(
                child: results.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          Text(
                            _files.isEmpty
                                ? t(
                                    'Projekt zatím nemá žádné přílohy. Přidejte soubor k osobě, do Pramenů nebo do deníku.',
                                    'This project has no attachments yet. Add a file to a profile, Sources or the research log.',
                                  )
                                : t(
                                    'Výběru neodpovídá žádný soubor.',
                                    'No files match this selection.',
                                  ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        key: ValueKey((_location, _kind, _order, _search.text)),
                        padding: const EdgeInsets.only(bottom: 20),
                        itemCount: results.length,
                        itemBuilder: (_, i) => _tile(results[i], gallery),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tile(_BrowserFile row, List<Json> gallery) {
    final details = [
      if (row.size != null) _size(row.size!),
      row.details,
    ].join('  ·  ');
    return Card.outlined(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        leading: Icon(switch (row.kind) {
          _FileKind.image => Icons.image_outlined,
          _FileKind.pdf => Icons.picture_as_pdf_outlined,
          _FileKind.text => Icons.description_outlined,
          _ => Icons.insert_drive_file_outlined,
        }, color: Theme.of(context).colorScheme.primary),
        title: Text(row.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: Tooltip(
          message: details,
          child: Text(details, maxLines: 4, overflow: TextOverflow.ellipsis),
        ),
        trailing: widget.saveCopy(row.file),
        onTap: () => widget.open(row.file, gallery),
      ),
    );
  }
}
