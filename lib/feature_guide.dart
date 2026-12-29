import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart' show fold;

part 'guide_basics.dart';
part 'guide_files.dart';
part 'guide_people.dart';
part 'guide_projects.dart';

class _Topic {
  const _Topic(this.titleCs, this.titleEn, this.textCs, this.textEn);
  final String titleCs, titleEn, textCs, textEn;
}

class _Chapter {
  const _Chapter(this.icon, this.cs, this.en, this.topics);
  final IconData icon;
  final String cs, en;
  final List<_Topic> topics;
}

const _chapters = [
  _Chapter(Icons.explore_outlined, 'Začínáme', 'Getting started', _startTopics),
  _Chapter(Icons.account_tree_outlined, 'Rodokmen', 'Family tree', _treeTopics),
  _Chapter(
    Icons.people_alt_outlined,
    'Osoby a rodina',
    'People and families',
    _peopleTopics,
  ),
  _Chapter(Icons.menu_book_outlined, 'Prameny', 'Sources', _sourceTopics),
  _Chapter(
    Icons.edit_note_rounded,
    'Badatelský deník',
    'Research log',
    _logTopics,
  ),
  _Chapter(
    Icons.folder_open_outlined,
    'Všechny soubory',
    'All files',
    _fileTopics,
  ),
  _Chapter(Icons.folder_copy_outlined, 'Projekty', 'Projects', _projectTopics),
  _Chapter(Icons.settings_outlined, 'Nastavení', 'Settings', _settingsTopics),
];

class FeatureGuide extends StatefulWidget {
  const FeatureGuide({super.key, required this.en});
  final bool en;

  @override
  State<FeatureGuide> createState() => _FeatureGuideState();
}

class _FeatureGuideState extends State<FeatureGuide> {
  final search = TextEditingController();
  final focus = FocusNode();
  _Chapter selected = _chapters.first;
  String query = '';

  String t(String cs, String en) => widget.en ? en : cs;

  @override
  void dispose() {
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  void clearSearch() {
    search.clear();
    focus.unfocus();
    setState(() => query = '');
  }

  void find() {
    focus.requestFocus();
    search.selection = TextSelection(
      baseOffset: 0,
      extentOffset: search.text.length,
    );
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyF, control: true): find,
      const SingleActivator(LogicalKeyboardKey.keyF, meta: true): find,
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final scale = MediaQuery.textScalerOf(context);
                  final wide = bounds.maxWidth >= 520 + scale.scale(320);
                  final short = bounds.maxHeight < 110 + scale.scale(92);
                  return Column(
                    children: [
                      if (!wide && !short) _title(),
                      Padding(
                        padding: EdgeInsets.fromLTRB(
                          0,
                          wide ? 18 : 0,
                          16,
                          short ? 0 : 12,
                        ),
                        child: Row(
                          children: [
                            if (wide)
                              SizedBox(width: 304, child: _title())
                            else if (short)
                              const BackButton()
                            else
                              const SizedBox(width: 16),
                            Expanded(child: _searchBox()),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (wide) SizedBox(width: 288, child: _index()),
                            Expanded(
                              child: query.isNotEmpty
                                  ? _results()
                                  : wide
                                  ? _reader()
                                  : _index(compact: true),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _title() => Row(
    children: [
      const BackButton(),
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            t('Popis funkcí', 'Feature guide'),
            style: const TextStyle(
              fontFamily: 'AtlasSerif',
              fontSize: 24,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    ],
  );

  Widget _searchBox() => TextField(
    controller: search,
    focusNode: focus,
    textInputAction: TextInputAction.search,
    onChanged: (value) => setState(() => query = fold(value.trim())),
    decoration: InputDecoration(
      filled: true,
      fillColor: Theme.of(context).colorScheme.surface,
      prefixIcon: const Icon(Icons.search),
      hintText: t('Hledat v nápovědě', 'Search the guide'),
      hintMaxLines: 1,
      suffixIcon: search.text.isEmpty
          ? null
          : IconButton(
              tooltip: t('Vymazat hledání', 'Clear search'),
              onPressed: clearSearch,
              icon: const Icon(Icons.close),
            ),
    ),
  );

  Widget _index({bool compact = false}) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      primary: false,
      key: PageStorageKey(compact ? 'guide-index' : 'guide-sidebar'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      children: [
        for (final chapter in _chapters)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              borderRadius: BorderRadius.circular(12),
              color: compact ? colors.surface : Colors.transparent,
              clipBehavior: Clip.antiAlias,
              child: compact
                  ? ExpansionTile(
                      key: PageStorageKey(chapter.cs),
                      leading: Icon(chapter.icon),
                      title: Text(t(chapter.cs, chapter.en)),
                      shape: const Border(),
                      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _articles(chapter.topics),
                    )
                  : ListTile(
                      selected: query.isEmpty && selected == chapter,
                      selectedTileColor: colors.primary,
                      selectedColor: colors.onPrimary,
                      leading: Icon(chapter.icon),
                      title: Text(t(chapter.cs, chapter.en)),
                      onTap: () {
                        selected = chapter;
                        clearSearch();
                      },
                    ),
            ),
          ),
      ],
    );
  }

  Widget _reader() => ListView(
    key: PageStorageKey(selected.cs),
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
    children: [_section(selected, selected.topics)],
  );

  Widget _results() {
    final terms = query.split(RegExp(r'\s+'));
    final sections = <Widget>[];
    for (final chapter in _chapters) {
      final label = t(chapter.cs, chapter.en);
      final matches = chapter.topics.where((topic) {
        final title = t(topic.titleCs, topic.titleEn);
        final body = t(topic.textCs, topic.textEn);
        final text = fold('$label $title $body');
        return terms.every(text.contains);
      }).toList();
      if (matches.isNotEmpty) sections.add(_section(chapter, matches));
    }
    return ListView(
      key: ValueKey(query),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: sections.isEmpty
          ? [
              Text(
                t(
                  'Žádné téma neodpovídá hledání. Zkuste třeba „záloha“ nebo „příjmení“.',
                  'No matching topics. Try “backup” or “surname”.',
                ),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ]
          : sections,
    );
  }

  Widget _section(_Chapter chapter, List<_Topic> topics) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      color: colors.surface,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                t(chapter.cs, chapter.en),
                style: TextStyle(
                  fontFamily: 'AtlasSerif',
                  fontSize: 24,
                  color: colors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ..._articles(topics),
          ],
        ),
      ),
    );
  }

  List<Widget> _articles(List<_Topic> topics) {
    final theme = Theme.of(context);
    return [
      for (final topic in topics) ...[
        if (topic != topics.first) const Divider(height: 32),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(
            t(topic.titleCs, topic.titleEn),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(height: 6),
        SelectionArea(
          child: Text(
            t(topic.textCs, topic.textEn),
            style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
          ),
        ),
      ],
    ];
  }
}
