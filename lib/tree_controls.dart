part of 'tree.dart';

extension _TreeControls on TreeViewState {
  String get _root => focus ?? _families.ancestry.defaultRoot(_shown)!;

  String _sideName(ParentSide side) => side == ParentSide.paternal
      ? t('Otcovská linie', 'Paternal line')
      : t('Mateřská linie', 'Maternal line');

  String get _modeName => _inFan ? t('Vějíř', 'Fan') : t('Strom', 'Tree');

  String get _phoneTitle => !_ancestorsOnly
      ? widget.data.title
      : [_modeName, if (_side != null) _sideName(_side!)].join(' · ');

  Future<void> _changeRoot() async {
    final id = await choose(context, t, t('Výchozí osoba', 'Starting person'), {
      for (final p in widget.data.people.values) p.id: p.pickerLabel,
    }, search: true);
    if (mounted && id != null) select(id);
  }

  void _switchView(bool fan) {
    if (fan == _inFan) return;
    _showAncestors(_root, fan: fan, side: _side);
  }

  Widget _viewButtons({BuildContext? sheet, bool icons = true}) {
    void run(VoidCallback action) {
      if (sheet == null) {
        action();
      } else {
        Navigator.pop(sheet, action);
      }
    }

    return SegmentedButton<bool>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        selectedBackgroundColor: Theme.of(context).colorScheme.primary,
        selectedForegroundColor: Theme.of(context).colorScheme.onPrimary,
      ),
      segments: [
        ButtonSegment(
          value: false,
          icon: icons
              ? const Icon(Icons.account_tree_outlined, size: 18)
              : null,
          label: Text(t('Strom', 'Tree')),
        ),
        ButtonSegment(
          value: true,
          icon: icons ? const Icon(Icons.donut_large, size: 18) : null,
          label: Text(t('Vějíř', 'Fan')),
          tooltip: t('Vějířový graf předků', 'Ancestor fan chart'),
        ),
      ],
      selected: {_inFan},
      onSelectionChanged: (value) => run(() => _switchView(value.single)),
    );
  }

  List<Widget> _lineButtons({BuildContext? sheet, bool icons = true}) {
    void apply(ParentSide? side) {
      void change() => _showAncestors(_root, fan: _inFan, side: side);
      if (sheet == null) {
        change();
      } else {
        Navigator.pop(sheet, change);
      }
    }

    return [
      for (final side in ParentSide.values)
        FilterChip(
          showCheckmark: false,
          avatar: icons
              ? Icon(
                  side == ParentSide.paternal ? Icons.male : Icons.female,
                  color: personAccent(
                    side == ParentSide.paternal ? 'M' : 'F',
                    Theme.of(context).colorScheme,
                  ),
                  size: 19,
                )
              : null,
          label: Text(_sideName(side)),
          selected: _side == side,
          onSelected: (value) => apply(value ? side : null),
        ),
    ];
  }

  Widget? _selectionLabel() {
    if (_selection == null) return null;
    final label = Text(
      '$_selection · $_counts',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall,
    );
    if (!_ancestorsOnly) return label;
    return Tooltip(
      message: t('Výchozí osoba', 'Starting person'),
      child: TextButton.icon(
        onPressed: _changeRoot,
        icon: const Icon(Icons.person_search_outlined, size: 20),
        label: label,
      ),
    );
  }

  Widget _generationControl() {
    final fan = _fan!;
    if (fan.depthShown == 0) return const SizedBox.shrink();
    final label = t('Generace předků', 'Ancestor generations');
    final count = '${fan.depthShown}${fan.more ? '+' : ''}';
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 2,
      borderRadius: BorderRadius.circular(22),
      child: PopupMenuButton<int>(
        tooltip: label,
        initialValue: _rings,
        onSelected: (rings) {
          if (mounted && _inFan && rings != _rings) {
            _showAncestors(focus!, fan: true, side: _side, rings: rings);
          }
        },
        itemBuilder: (_) => [
          PopupMenuItem(
            enabled: false,
            child: Text(
              t(
                'Nejvyšší počet generací předků',
                'Maximum ancestor generations',
              ),
            ),
          ),
          for (var n = 1; n <= FanPlan.maxRings; n++)
            CheckedPopupMenuItem(
              value: n,
              checked: _rings == n,
              child: Text('$n'),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.layers_outlined, size: 20),
              const SizedBox(width: 6),
              Text(
                frame.width > MediaQuery.textScalerOf(context).scale(540)
                    ? '$label · $count'
                    : count,
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
      ),
    );
  }

  String? get _emptyLine {
    if (!_ancestorsOnly || _shown!.length > 1) return null;
    return switch (_side) {
      ParentSide.paternal => t('Otec není uveden.', 'No father recorded.'),
      ParentSide.maternal => t('Matka není uvedena.', 'No mother recorded.'),
      null => t('Rodiče nejsou uvedeni.', 'No parents recorded.'),
    };
  }
}
