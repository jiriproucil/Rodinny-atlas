import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Staggered siblings can pass between the other family’s cards', () {
    final atlas = Atlas('Overlapping generations');
    const years = [1800, 1845, 1844, 1863, 1907, 1868, 1880, 1888, 1889];
    const parents = [0, 0, 1, 3, 1, 2, 1, 1];
    for (final (i, year) in years.indexed) {
      final id = 'p$i';
      atlas.people[id] = Person(id, id, '', events: [event('BIRT', '$year')]);
      if (i > 0) {
        atlas.families.add(
          Family('f$i', ['p${parents[i - 1]}'], children: {id: 'birth'}),
        );
      }
    }

    final plan = TreePlan(atlas, null);
    expect(plan.familyLines, hasLength(parents.length));
    final segments = <(FamilyPath, Rect)>[];
    for (final link in plan.familyLines) {
      for (final (a, b) in link.segments) {
        final line = Rect.fromPoints(a, b).inflate(.1);
        for (final (other, segment) in segments) {
          if (other == link) continue;
          expect(
            line.overlaps(segment),
            isFalse,
            reason: '${link.family.id} / ${other.family.id}',
          );
        }
        segments.add((link, line));
      }
    }
  });

  test('Reversed branches keep separate stems and contrasting inks', () {
    final atlas = Atlas('Opposite rows');
    for (final id in ['A', 'B', 'C', 'z', 'y', 'x']) {
      atlas.people[id] = Person(id, id, '');
    }
    // Both rows are fixed blocks. The two outer links start with the same
    // palette index and the upper and lower ports initially line up.
    atlas.families.addAll([
      Family('ax', ['A'], children: {'x': 'birth'}),
      Family(
        'siblings',
        [],
        children: {'A': 'birth', 'B': 'birth', 'C': 'birth'},
      ),
      Family('zy', ['z', 'y']),
      Family('yx', ['y', 'x']),
      Family('cz', ['C'], children: {'z': 'birth'}),
      Family('by', ['B'], children: {'y': 'birth'}),
    ]);
    final plan = TreePlan(atlas, null);
    final links = plan.familyLines.where((l) => l.family.children.length == 1);
    expect(links.map((l) => l.colorIndex).toSet(), hasLength(3));
    final vertical = <(FamilyPath, Rect)>[];
    for (final link in links) {
      for (final (a, b) in link.segments) {
        if (a.dx != b.dx || a == b) continue;
        final line = Rect.fromPoints(a, b);
        for (final (other, stem) in vertical) {
          if (other == link ||
              stem.bottom < line.top ||
              stem.top > line.bottom) {
            continue;
          }
          expect((line.left - stem.left).abs(), greaterThanOrEqualTo(10));
        }
        vertical.add((link, line));
      }
    }
    expect(vertical, hasLength(6));
    final repeat = TreePlan(atlas, null);
    expect(
      repeat.familyLines.map((l) => l.colorIndex),
      plan.familyLines.map((l) => l.colorIndex),
    );
    expect(
      repeat.familyLines.map((l) => l.segments),
      plan.familyLines.map((l) => l.segments),
    );
  });

  test('A focused branch uses a local gap for a parent in an earlier row', () {
    final atlas = Atlas('Two parent links');
    for (final id in ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h']) {
      atlas.people[id] = Person(id, id, '');
    }
    atlas.families.addAll([
      Family('long', ['a'], children: {'h': 'birth'}),
      Family(
        'first',
        ['a'],
        children: {'b': 'birth', 'c': 'birth', 'd': 'birth'},
      ),
      Family(
        'next',
        ['b'],
        children: {'e': 'birth', 'f': 'birth', 'g': 'birth'},
      ),
      Family('last', ['e'], children: {'h': 'adopted'}),
    ]);
    final plan = TreePlan(atlas, atlas.people.keys.toSet());
    final long = plan.familyLines.singleWhere((l) => l.family.id == 'long');
    final span = (plan.points['a']!.dx - plan.points['h']!.dx).abs();
    expect(long.bounds.width, lessThan(span + cardWidth));
    for (final (a, b) in long.segments) {
      final line = Rect.fromPoints(a, b).inflate(.1);
      for (final p in plan.points.values) {
        expect(
          line.overlaps((p & const Size(cardWidth, cardHeight)).deflate(1)),
          isFalse,
        );
      }
    }
  });

  test('Long links stay local through staggered rows of cards', () {
    final atlas = Atlas('Routing');
    void person(String id, int year) {
      atlas.people[id] = Person(id, id, '', events: [event('BIRT', '$year')]);
    }

    // Alternating odd/even row lengths stagger the gaps between cards.
    person('parent', 1800);
    person('child', 1890);
    atlas.families.add(
      Family('long', ['parent'], children: {'child': 'birth'}),
    );
    for (var i = 0; i < 11; i++) {
      person('a$i', 1830);
      if (i < 10) person('b$i', 1860);
    }
    final plan = TreePlan(atlas, null);
    final line = plan.familyLines.single;
    final a = plan.points['parent']!.dx + cardWidth / 2;
    final b = plan.points['child']!.dx + cardWidth / 2;
    expect(line.bounds.width, lessThan((a - b).abs() + 2 * xStep));
    expect(line.bounds.left, greaterThanOrEqualTo(0));
    expect(line.bounds.right, lessThan(plan.size.width));
    for (final part in line.path.computeMetrics()) {
      final segment = Rect.fromPoints(
        part.getTangentForOffset(0)!.position,
        part.getTangentForOffset(part.length)!.position,
      ).inflate(.1);
      for (final p in plan.points.values) {
        final card = p & const Size(cardWidth, cardHeight);
        expect(segment.overlaps(card.deflate(1)), isFalse);
      }
    }
  });

  test('A branch off a vertical trunk has a visible junction', () {
    final atlas = Atlas('Routing');
    for (var i = 0; i < 4; i++) {
      atlas.people['p$i'] = Person(
        'p$i',
        'p$i',
        '',
        events: [event('BIRT', '${1800 + i * 30}')],
      );
    }
    atlas.families.add(
      Family(
        'siblings',
        ['p0'],
        children: {'p1': 'birth', 'p2': 'birth', 'p3': 'birth'},
      ),
    );
    final plan = TreePlan(atlas, null);
    final middle = plan.points['p2']!.dy;
    expect(plan.points['p1']!.dy, lessThan(middle));
    expect(plan.points['p3']!.dy, greaterThan(middle));
    expect(
      plan.familyLines.single.joints.any(
        (p) => p.dy < middle && p.dy > plan.points['p1']!.dy + cardHeight,
      ),
      isTrue,
    );
  });
}
