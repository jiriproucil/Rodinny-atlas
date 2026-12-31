part of 'tree.dart';

typedef PhoneTreeActions = ({
  VoidCallback menu,
  VoidCallback projects,
  VoidCallback search,
  VoidCallback relationship,
  VoidCallback? pdf,
});

extension _PhoneTree on TreeViewState {
  Widget _phoneHeader(PhoneTreeActions actions) {
    final colors = Theme.of(context).colorScheme;
    final selection = _selection;
    return Material(
      color: colors.surface,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          children: [
            IconButton(
              tooltip: t('Nabídka', 'Menu'),
              onPressed: actions.menu,
              icon: const Icon(Icons.menu),
            ),
            Expanded(
              child: InkWell(
                onTap: actions.projects,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _phoneTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      selection ?? t('Rodokmen', 'Family tree'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'AtlasSerif',
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (history.isNotEmpty)
              IconButton(
                tooltip: t('Zpět', 'Back'),
                onPressed: back,
                icon: const Icon(Icons.arrow_back),
              ),
            IconButton.filledTonal(
              tooltip: t('Možnosti rodokmenu', 'Tree options'),
              onPressed: () => _phoneOptions(actions),
              isSelected: selection != null || _dimDeceased,
              icon: const Icon(Icons.tune),
            ),
            IconButton(
              tooltip: t('Najít osobu', 'Find person'),
              onPressed: actions.search,
              icon: const Icon(Icons.search),
            ),
            IconButton.filled(
              tooltip: t('Přidat osobu', 'Add person'),
              onPressed: widget.onNew,
              icon: const Icon(Icons.person_add_alt),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _phoneOptions(PhoneTreeActions actions) async {
    final canLink = widget.data.people.length >= 2;
    final action = await showModalBottomSheet<VoidCallback>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(
          IconData icon,
          String label,
          VoidCallback? run, {
          bool selected = false,
        }) => ListTile(
          leading: Icon(icon),
          title: Text(label),
          selected: selected,
          subtitle: selected && _selection != null
              ? Text('$_selection · $_counts')
              : null,
          trailing: selected ? const Icon(Icons.check) : null,
          enabled: run != null,
          onTap: run == null ? null : () => Navigator.pop(sheet, run),
        );

        final views = Column(
          children: [
            _viewButtons(sheet: sheet),
            if (_ancestorsOnly)
              item(
                Icons.person_search_outlined,
                t('Výchozí osoba', 'Starting person'),
                actions.search,
                selected: true,
              ),
            item(
              Icons.account_tree_outlined,
              t('Celý strom', 'Whole tree'),
              () {
                if (_selection != null) whole();
              },
              selected: _selection == null,
            ),
            if (!_ancestorsOnly)
              item(
                Icons.person_search_outlined,
                t('Větev osoby', 'Person branch'),
                actions.search,
                selected: focus != null,
              ),
            item(
              Icons.manage_search,
              t('Podle příjmení', 'By surname'),
              _filterSurname,
              selected: _surname != null,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: _lineButtons(sheet: sheet),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.tonality),
              title: Text(t('Ztlumit zemřelé', 'Dim deceased')),
              value: _dimDeceased,
              onChanged: (value) =>
                  Navigator.pop(sheet, () => _setDimDeceased(value)),
            ),
          ],
        );
        final tools = Column(
          children: [
            item(
              Icons.family_restroom,
              t('Propojit rodinu', 'Link a family'),
              canLink ? widget.onLinkFamily : null,
            ),
            item(
              Icons.route_outlined,
              t('Příbuzenská cesta', 'Relationship path'),
              canLink ? actions.relationship : null,
            ),
            item(
              Icons.picture_as_pdf_outlined,
              t('Uložit celý rodokmen jako PDF', 'Save whole tree as PDF'),
              actions.pdf,
            ),
          ],
        );
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: LayoutBuilder(
              builder: (context, bounds) => bounds.maxWidth >= 560
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: views),
                        Expanded(child: tools),
                      ],
                    )
                  : Column(children: [views, const Divider(height: 1), tools]),
            ),
          ),
        );
      },
    );
    if (mounted) action?.call();
  }
}
