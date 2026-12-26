import 'model.dart';

enum RelativeRole { parent, partner, sibling, child }

/// The sibling selection contains explicit links. Shared parents are shown
/// separately so editing a name cannot turn an inferred link into a saved one.
class PersonRelationships {
  PersonRelationships(this.source, this.id) {
    for (final f in source.families) {
      if (f.children.containsKey(id)) {
        selected[RelativeRole.parent]!.addAll(f.parents);
        if (f.siblingGroup) {
          selected[RelativeRole.sibling]!.addAll(
            f.children.keys.where((c) => c != id),
          );
        }
      }
      if (f.parents.contains(id)) {
        selected[RelativeRole.partner]!.addAll(f.parents.where((p) => p != id));
        selected[RelativeRole.child]!.addAll(f.children.keys);
      }
    }
    for (final role in RelativeRole.values) {
      original[role] = {...selected[role]!};
    }
  }

  final Atlas source;
  final String id;
  final selected = {for (final role in RelativeRole.values) role: <String>{}};
  final original = <RelativeRole, Set<String>>{};

  Map<String, Set<String>> sharedParents() {
    final shared = <String, Set<String>>{};
    for (final f in source.families) {
      final parents = f.parents
          .where(selected[RelativeRole.parent]!.contains)
          .toList();
      // Imported families can document a marriage or adoption without
      // naming either parent. Edit those links in the family details.
      final unnamed =
          f.parents.isEmpty && !f.siblingGroup && f.children.containsKey(id);
      if (parents.isEmpty && !unnamed) continue;
      for (final c in f.children.keys.where((c) => c != id)) {
        (shared[c] ??= {}).addAll(parents);
      }
    }
    return shared;
  }

  // A sibling can be recorded explicitly or inferred from a shared parent.
  // Compare the entire result because adding two children can affect their
  // relationship to each other even when neither is the person being edited.
  Set<(String, String)> newSiblingParents(List<Family> families) =>
      addedSiblingParents(source.families, families);

  static Set<(String, String)> addedSiblingParents(
    List<Family> before,
    List<Family> families,
  ) {
    Set<(String, String)> overlaps(List<Family> groups) {
      final parentsOf = <String, Set<String>>{};
      for (final f in groups) {
        for (final child in f.children.keys) {
          (parentsOf[child] ??= {}).addAll(f.parents);
        }
      }
      return {
        for (final entry in parentsOf.entries)
          for (final parent in entry.value)
            if (parentsOf[parent]?.any(entry.value.contains) == true)
              (parent, entry.key),
        for (final f in groups.where((f) => f.parents.isEmpty))
          for (final child in f.children.keys)
            for (final parent in parentsOf[child]!)
              if (f.children.containsKey(parent)) (parent, child),
      };
    }

    final proposed = overlaps(families);
    if (proposed.isEmpty) return proposed;
    return proposed.difference(overlaps(before));
  }

  // Build on detached family records. A validation error or a cancelled edit
  // must leave even the original family groupings and marriage dates intact.
  List<Family> buildFamilies({bool allowSiblingParent = false}) {
    final next = Atlas(source.title)
      ..people.addAll(source.people)
      ..families.addAll(source.families.map((f) => Family.read(f.toJson())));
    final parents = selected[RelativeRole.parent]!;
    final partners = selected[RelativeRole.partner]!;
    final children = selected[RelativeRole.child]!;
    final siblings = selected[RelativeRole.sibling]!;
    final fragments = <Family>[];

    void preserveChildren(List<String> remaining, Map<String, String> links) {
      if (remaining.isNotEmpty && links.isNotEmpty) {
        // The surviving parent alone does not identify a different union.
        // Keep children from the same original family together.
        fragments.add(
          Family(newId(), remaining, children: links, separateParentage: true),
        );
      }
    }

    for (final f in next.families.toList()) {
      if (f.children.containsKey(id)) {
        if (f.parents.isEmpty) {
          if (!f.siblingGroup) continue;
          if (f.children.keys.every((c) => c == id || siblings.contains(c))) {
            continue;
          }
          final ownKind = f.children.remove(id)!;
          // Other members keep their group, even when just one link is removed.
          for (final c in f.children.keys.where(siblings.contains)) {
            fragments.add(
              Family(newId(), [], children: {id: ownKind, c: f.children[c]!}),
            );
          }
        } else {
          if (f.parents.every(parents.contains)) continue;
          preserveChildren(f.parents.where(parents.contains).toList(), {
            id: f.children.remove(id)!,
          });
        }
      } else if (f.parents.contains(id)) {
        final others = f.parents.where((p) => p != id).toList();
        if (others.any((p) => !partners.contains(p))) {
          // Dissolve only the partnership. Both people's parentage survives.
          f.removeParent(id);
          preserveChildren(
            [id],
            {
              for (final c in f.children.keys.where(children.contains))
                c: f.children[c]!,
            },
          );
        } else {
          final removed = f.children.keys
              .where((c) => !children.contains(c))
              .toList();
          if (removed.isEmpty) continue;
          preserveChildren(others, {
            for (final c in removed) c: f.children.remove(c)!,
          });
        }
      } else {
        continue;
      }
      if (f.emptyLink) next.families.remove(f);
    }

    next.families.addAll(fragments);
    for (final partner in partners) {
      final newlyConflicting =
          (parents.contains(partner) &&
              !(original[RelativeRole.partner]!.contains(partner) &&
                  original[RelativeRole.parent]!.contains(partner))) ||
          (children.contains(partner) &&
              !(original[RelativeRole.partner]!.contains(partner) &&
                  original[RelativeRole.child]!.contains(partner))) ||
          (siblings.contains(partner) &&
              !(original[RelativeRole.partner]!.contains(partner) &&
                  original[RelativeRole.sibling]!.contains(partner)));
      if (newlyConflicting) {
        throw FamilyLinkConflict(FamilyLinkIssue.incompatibleRoles, partner);
      }
      if (!next.families.any(
        (f) => f.parents.contains(id) && f.parents.contains(partner),
      )) {
        next.connectFamily({id, partner}, {}, 'birth');
      }
    }
    for (final parent in parents.difference(original[RelativeRole.parent]!)) {
      next.connectFamily({parent}, {id}, 'birth');
    }
    final addedChildren = children.difference(original[RelativeRole.child]!);
    if (addedChildren.isNotEmpty) {
      next.connectFamily({id}, addedChildren, 'birth');
    }
    for (final sibling in siblings) {
      final existing = original[RelativeRole.sibling]!.contains(sibling);
      final direct = parents.contains(sibling) || children.contains(sibling);
      if (!direct &&
          (next.wouldCycle(id, sibling) || next.wouldCycle(sibling, id)) &&
          !(existing &&
              (source.wouldCycle(id, sibling) ||
                  source.wouldCycle(sibling, id)))) {
        throw FamilyLinkConflict(FamilyLinkIssue.cycle, sibling);
      }
      if (existing) continue;
      next.families.add(
        Family(newId(), [], children: {id: 'unknown', sibling: 'unknown'}),
      );
    }
    next.pruneRedundantSiblingLinks();
    if (!allowSiblingParent) {
      final conflict = newSiblingParents(next.families).firstOrNull;
      if (conflict != null) {
        throw FamilyLinkConflict(
          FamilyLinkIssue.incompatibleRoles,
          conflict.$2,
        );
      }
    }
    return next.families;
  }
}
