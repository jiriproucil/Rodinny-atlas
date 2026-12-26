import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dated in [false, true]) {
    test('A new descendant stays on the same side as the whole branch '
        '(dated: $dated)', () {
      final atlas = Atlas('Asymmetric branches');
      final depth = <String, int>{};
      void add(String id, [String? parent]) {
        depth[id] = parent == null ? 0 : depth[parent]! + 1;
        atlas.people[id] = Person(
          id,
          id,
          '',
          events: [if (dated) event('BIRT', '${1800 + 28 * depth[id]!}')],
        );
        if (parent != null) {
          atlas.families.add(Family('f$id', [parent], children: {id: 'birth'}));
        }
      }

      add('root');
      add('a', 'root');
      add('b', 'root');
      add('b3', 'b');
      add('b4', 'b3');
      add('b5', 'b4');
      add('b6', 'b');
      add('b7', 'b6');
      add('a8', 'a');
      add('b9', 'b6');
      add('b10', 'b6');
      add('b11', 'b10');
      add('b12', 'b6');
      add('b13', 'b4');
      add('b14', 'b12');
      add('b15', 'b');
      add('b16', 'b6');
      final before = TreePlan(atlas, null).points;
      final side = (before['a']!.dx - before['b']!.dx).sign;
      add('a17', 'a8');
      final after = TreePlan(atlas, null).points;
      for (final p in [before, after]) {
        for (final id in p.keys.where((id) => id.startsWith('a'))) {
          for (final cousin in p.keys.where((id) => id.startsWith('b'))) {
            if (depth[id] != depth[cousin]) continue;
            expect(
              (p[id]!.dx - p[cousin]!.dx).sign,
              side,
              reason: '$id and $cousin',
            );
          }
        }
      }
    });
  }

  test('Crowded generations use extra height without splitting households', () {
    final atlas = Atlas('Many households');
    void person(String id, int year) {
      atlas.people[id] = Person(id, id, '', events: [event('BIRT', '$year')]);
    }

    person('root', 1800);
    final siblings = <String, String>{};
    for (var i = 0; i < 16; i++) {
      final year = i < 8 ? 1860 : 1877;
      person('p$i', 1830);
      siblings['p$i'] = 'birth';
      person('child$i', year);
      person('partner$i', year + 1);
      person('sibling$i', year + 3);
      atlas.families.addAll([
        Family(
          'family$i',
          ['p$i'],
          children: {'child$i': 'birth', 'sibling$i': 'birth'},
        ),
        Family('couple$i', ['child$i', 'partner$i']),
      ]);
    }
    atlas.families.add(Family('root', ['root'], children: siblings));
    final original = atlas.toJson().toString();
    final plan = TreePlan(atlas, null);
    final points = plan.points;
    expect(points['child0']!.dy, lessThan(points['child8']!.dy));
    expect(plan.size.width, lessThan(36 * xStep));
    for (var i = 0; i < 16; i++) {
      final child = points['child$i']!;
      expect(points['p$i']!.dy + cardHeight, lessThan(child.dy));
      expect(points['sibling$i']!.dy, child.dy);
      expect(points['partner$i']!.dy, child.dy);
      expect((points['partner$i']!.dx - child.dx).abs(), lessThan(xStep));
    }
    final cards = [
      for (final p in points.values) p & const Size(cardWidth, cardHeight),
    ];
    for (final (i, card) in cards.indexed) {
      expect(cards.skip(i + 1).any(card.overlaps), isFalse);
    }
    for (final path in plan.familyLines) {
      for (final (from, to) in path.segments) {
        final line = Rect.fromPoints(from, to).inflate(.1);
        expect(cards.any((card) => card.deflate(1).overlaps(line)), isFalse);
      }
    }
    expect(TreePlan(atlas, null).points, points);
    expect(atlas.toJson().toString(), original);
  });
}
