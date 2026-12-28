part of 'main.dart';

extension _RelativeLabel on RelativeRole {
  String label(Tr t) => switch (this) {
    RelativeRole.parent => t('Rodiče', 'Parents'),
    RelativeRole.partner => t('Partner / partnerka', 'Partner'),
    RelativeRole.sibling => t('Sourozenci', 'Siblings'),
    RelativeRole.child => t('Děti', 'Children'),
  };
}

class _EditFamilyFields extends StatefulWidget {
  const _EditFamilyFields(this.draft, this.t);
  final PersonRelationships draft;
  final Tr t;

  @override
  State<_EditFamilyFields> createState() => _EditFamilyFieldsState();
}

class _EditFamilyFieldsState extends State<_EditFamilyFields> {
  Future<void> pick(RelativeRole role, Map<String, Set<String>> shared) async {
    final draft = widget.draft, t = widget.t;
    final chosen = {...draft.selected[role]!};
    final people = draft.source.people;
    final candidates = people.values.where((p) => p.id != draft.id).toList();
    bool checked(String id) => shared.containsKey(id) || chosen.contains(id);
    candidates.sort((a, b) {
      if (checked(a.id) != checked(b.id)) return checked(a.id) ? -1 : 1;
      return fold(a.pickerLabel).compareTo(fold(b.pickerLabel));
    });
    var query = '';
    final searchKey = GlobalKey();
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) {
          final visible = candidates
              .where((p) => fold(p.pickerLabel).contains(query))
              .toList();
          final short = shortDialog(ctx);
          final inline = short && MediaQuery.sizeOf(ctx).width >= 450;
          final actions = [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(t('Zrušit', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('Hotovo', 'Done')),
            ),
          ];
          return AlertDialog(
            // The full title and actions only fit after the keyboard has left.
            key: ValueKey(short),
            insetPadding: short
                ? const EdgeInsets.all(4)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            contentPadding: short ? const EdgeInsets.all(8) : null,
            actionsPadding: short
                ? const EdgeInsets.symmetric(horizontal: 8)
                : null,
            title: short ? null : Text(role.label(t)),
            semanticLabel: role.label(t),
            content: SizedBox(
              width: 420,
              height: 390,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: searchKey,
                          decoration: InputDecoration(
                            labelText: t('Hledat osobu', 'Find a person'),
                            prefixIcon: const Icon(Icons.search),
                          ),
                          onChanged: (value) =>
                              refresh(() => query = fold(value.trim())),
                        ),
                      ),
                      if (inline) ...actions,
                    ],
                  ),
                  Expanded(
                    child: visible.isEmpty
                        ? Center(
                            child: Text(
                              t(
                                'Žádná odpovídající osoba.',
                                'No matching person.',
                              ),
                            ),
                          )
                        : ListView.builder(
                            itemCount: visible.length,
                            itemBuilder: (_, i) {
                              final p = visible[i];
                              final via = shared[p.id];
                              return CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(p.name),
                                subtitle: Text(
                                  via == null
                                      ? [
                                          if (p.maiden.isNotEmpty) p.maiden,
                                          p.years,
                                        ].join(' · ')
                                      : via.isEmpty
                                      ? t(
                                          'Neuvedení rodiče. Vazbu upravíte v podrobnostech rodiny na kartě osoby.',
                                          'Unnamed parents. Edit the link in the family details on the profile.',
                                        )
                                      : '${t("Přes rodiče", "Through parents")} · ${via.map((id) => people[id]!.name).join(", ")}',
                                ),
                                value: checked(p.id),
                                onChanged: via != null
                                    ? null
                                    : (value) => refresh(() {
                                        if (value == true) {
                                          chosen.add(p.id);
                                        } else {
                                          chosen.remove(p.id);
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
        },
      ),
    );
    if (result == true && mounted) {
      setState(() => draft.selected[role] = chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft, t = widget.t;
    final shared = draft.sharedParents();
    String summary(RelativeRole role) {
      final ids = {
        ...draft.selected[role]!,
        if (role == RelativeRole.sibling) ...shared.keys,
      };
      return ids.isEmpty
          ? t('Neuvedeno', 'Not recorded')
          : ids.map((id) => draft.source.people[id]!.name).join(', ');
    }

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(t('Rodinné vazby', 'Family relationships')),
      subtitle: Text(
        t(
          'Rodiče, partner / partnerka, sourozenci a děti',
          'Parents, partners, siblings and children',
        ),
      ),
      children: [
        for (final role in RelativeRole.values)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(role.label(t)),
            subtitle: Text(
              summary(role),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => pick(role, role == RelativeRole.sibling ? shared : {}),
          ),
      ],
    );
  }
}
