import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Adding a child to either sibling preserves their sides', () {
    for (final parent in ['a', 'b']) {
      final atlas = Atlas('Siblings');
      for (final id in ['root', 'a', 'b']) {
        atlas.people[id] = Person(id, id, '');
      }
      atlas.families.add(
        Family('siblings', ['root'], children: {'a': 'birth', 'b': 'birth'}),
      );
      final before = TreePlan(atlas, null).points;
      final branch = Family('branch', [parent]);
      atlas.families.add(branch);
      for (final id in ['child', 'second', 'third']) {
        atlas.people[id] = Person(id, id, '');
        branch.children[id] = 'birth';
        final after = TreePlan(atlas, null).points;
        expect(
          (after['a']!.dx - after['b']!.dx).sign,
          (before['a']!.dx - before['b']!.dx).sign,
        );
      }
    }
  });

  test('A short generation in a crowded period leaves other rows in place', () {
    final atlas = Atlas('Crowded calendar');
    void person(String id, int year) {
      atlas.people[id] = Person(id, id, '', events: [event('BIRT', '$year')]);
    }

    person('parent', 1900);
    for (var i = 0; i < 30; i++) {
      person('other$i', 1900 + i);
    }
    final before = TreePlan(atlas, null).points;
    // Estimated years can put two generations in the same time band.
    person('child', 1907);
    atlas.families.add(
      Family('short', ['parent'], children: {'child': 'birth'}),
    );
    final after = TreePlan(atlas, null).points;
    expect(after['parent']!.dy, lessThan(after['child']!.dy));
    for (final id in before.keys) {
      expect(after[id]!.dy, before[id]!.dy, reason: id);
    }
  });

  test('A new child cannot pull a married cousin into another branch', () {
    final atlas = Atlas('Cousins');
    const levels = [0, 1, 1, 2, 2, 3, 3, 3, 3, 4, 3, 3, 3, 4];
    void add(int i) {
      atlas.people['p$i'] = Person(
        'p$i',
        'p$i',
        '',
        events: [event('BIRT', '${1800 + 28 * levels[i]}')],
      );
    }

    for (var i = 0; i < 13; i++) {
      add(i);
    }
    void family(List<int> parents, [int? child]) {
      atlas.families.add(
        Family(
          'f${atlas.families.length}',
          [for (final p in parents) 'p$p'],
          children: {if (child != null) 'p$child': 'birth'},
        ),
      );
    }

    family([0], 1);
    family([0], 2);
    family([2], 3);
    family([2], 4);
    family([4], 5);
    family([4], 7);
    family([5, 6], 9);
    family([1], 10);
    family([3], 11);
    family([7, 8]);
    family([11, 12]);
    final before = TreePlan(atlas, null).points;
    add(13);
    atlas.families.last.children['p13'] = 'birth';
    final after = TreePlan(atlas, null).points;
    for (final points in [before, after]) {
      final side = (points['p1']!.dx - points['p2']!.dx).sign;
      for (final cousin in [5, 6, 7, 8, 11, 12]) {
        final a = points['p10']!, b = points['p$cousin']!;
        expect(a.dy, b.dy);
        expect((a.dx - b.dx).sign, side, reason: 'p10 and p$cousin');
      }
    }
  });

  for (final dated in [true, false]) {
    test('Extending one ancestral line does not split it with the other '
        '(dated: $dated)', () {
      final atlas = Atlas('Asymmetric pedigree');
      void add(int number, int? year) {
        final id = 'p$number';
        atlas.people[id] = Person(
          id,
          id,
          '',
          events: [if (year != null) event('BIRT', '$year')],
        );
      }

      // In an ancestor chart, person n has parents 2n and 2n + 1.
      void parents(int child, [int? fatherYear, int? motherYear]) {
        final father = 2 * child, mother = father + 1;
        add(father, fatherYear);
        add(mother, motherYear);
        atlas.families.add(
          Family(
            'f$child',
            ['p$father', 'p$mother'],
            children: {'p$child': 'birth'},
          ),
        );
      }

      add(1, dated ? 1960 : null);
      if (dated) {
        parents(1, 1930, 1932);
        parents(2, 1899, 1896);
        parents(3, 1897, 1895);
        parents(5, 1875, 1872);
        parents(4, 1878, 1876);
      } else {
        for (final child in [1, 2, 5, 4, 3, 9, 11, 22, 6, 8]) {
          parents(child);
        }
      }
      final before = TreePlan(atlas, null).points;
      parents(10, dated ? 1840 : null, dated ? 1841 : null);
      final after = TreePlan(atlas, null).points;

      // The father's two pairs of grandparents share a row with a pair
      // from the mother's side. The latter must stay outside both pairs.
      final maternal = dated ? [6, 7] : [12, 13];
      final side = (before['p2']!.dx - before['p3']!.dx).sign;
      for (final points in [before, after]) {
        for (final paternal in [8, 9, 10, 11]) {
          for (final other in maternal) {
            final a = points['p$paternal']!, b = points['p$other']!;
            expect(a.dy, b.dy);
            expect(
              (a.dx - b.dx).sign,
              side,
              reason: 'Ancestors $paternal and $other at $a and $b',
            );
          }
        }
      }
    });
  }
}
