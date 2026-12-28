part of 'tree.dart';

class _SurnameFilter {
  _SurnameFilter(this.names);
  final List<String> names;
  late final keys = names.map((s) => s.toLowerCase()).toSet();

  Set<String> members(Atlas data) => {
    for (final p in data.people.values)
      if (keys.contains(p.surname.trim().toLowerCase()) ||
          keys.contains(p.maiden.trim().toLowerCase()))
        p.id,
  };
}

class _SurnameSearch extends StatefulWidget {
  const _SurnameSearch(this.data, this.t, this.current);
  final Atlas data;
  final Tr t;
  final _SurnameFilter? current;

  @override
  State<_SurnameSearch> createState() => _SurnameSearchState();
}

class _SurnameSearchState extends State<_SurnameSearch> {
  // Keep the text field focused when the keyboard moves the dialog actions.
  final _contentKey = GlobalKey();
  String query = '';
  late final choices = _choices();
  late final selected = {
    for (final s in choices)
      if (widget.current?.keys.contains(s.key) == true) s.key,
  };

  List<({String key, String name, int count, String search})> _choices() {
    final counts = <String, int>{}, names = <String, String>{};
    for (final p in widget.data.people.values) {
      final seen = <String>{};
      for (final name in [p.surname.trim(), p.maiden.trim()]) {
        final key = name.toLowerCase();
        if (key.isEmpty || !seen.add(key)) continue;
        names.putIfAbsent(key, () => name);
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    return [
      for (final e in names.entries)
        (
          key: e.key,
          name: e.value,
          count: counts[e.key]!,
          search: fold(e.value),
        ),
    ]..sort((a, b) {
      final order = a.search.compareTo(b.search);
      return order == 0 ? a.key.compareTo(b.key) : order;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final matches = choices.where((s) => s.search.contains(query)).toList();
    final size = MediaQuery.sizeOf(context);
    final compact = size.height - MediaQuery.viewInsetsOf(context).bottom < 300;
    final inline = compact && size.width >= 500;
    final actions = [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Zrušit', 'Cancel')),
      ),
      FilledButton(
        onPressed: selected.isEmpty
            ? null
            : () => Navigator.pop(
                context,
                _SurnameFilter([
                  for (final s in choices)
                    if (selected.contains(s.key)) s.name,
                ]),
              ),
        child: Text(t('Zobrazit', 'Show')),
      ),
    ];
    return AlertDialog(
      key: ValueKey(compact),
      title: compact ? null : Text(t('Podle příjmení', 'By surname')),
      insetPadding: compact ? const EdgeInsets.all(4) : null,
      contentPadding: compact ? const EdgeInsets.fromLTRB(16, 8, 16, 4) : null,
      actionsPadding: compact ? const EdgeInsets.fromLTRB(8, 0, 8, 4) : null,
      content: SizedBox(
        key: _contentKey,
        width: inline ? 560 : 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      labelText: t('Hledat příjmení', 'Search surnames'),
                      prefixIcon: const Icon(Icons.search),
                      isDense: compact,
                    ),
                    onChanged: (value) =>
                        setState(() => query = fold(value.trim())),
                  ),
                ),
                if (inline) ...actions,
              ],
            ),
            Flexible(
              child: matches.isEmpty
                  ? SingleChildScrollView(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          choices.isEmpty
                              ? t(
                                  'V rodokmenu zatím chybí příjmení.',
                                  'No surnames in this tree yet.',
                                )
                              : t(
                                  'Žádné odpovídající příjmení.',
                                  'No matching surnames.',
                                ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: matches.length,
                      itemBuilder: (_, i) {
                        final s = matches[i];
                        return CheckboxListTile(
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                          title: Text(s.name),
                          secondary: Text('${s.count}'),
                          value: selected.contains(s.key),
                          onChanged: (value) => setState(() {
                            if (value == true) {
                              selected.add(s.key);
                            } else {
                              selected.remove(s.key);
                            }
                          }),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: inline ? null : actions,
    );
  }
}
