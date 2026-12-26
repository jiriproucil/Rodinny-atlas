import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Whole tree shares one chronology across branches and isolated people',
    () {
      final atlas = Atlas('Test');
      void person(String id, [String birth = '', String phrase = '']) {
        atlas.people[id] = Person(
          id,
          id,
          '',
          events: [
            if (birth.isNotEmpty || phrase.isNotEmpty)
              {...event('BIRT', birth), 'datePhrase': phrase},
          ],
        );
      }

      person('grandmother', '15. 5. 1942');
      person('child');
      person('grandchild', '2000');
      atlas.families.addAll([
        Family('modern', ['grandmother'], children: {'child': 'birth'}),
        Family('young', ['child'], children: {'grandchild': 'foster'}),
      ]);
      for (var i = 0; i < 16; i++) {
        person('other$i', 'ABT 1942');
      }
      person('ancestor', '', 'kolem roku 1744');
      person('partner', 'BET 1740 AND 1748');
      person('descendant', '1775-03-04');
      atlas.families.add(
        Family(
          'old',
          ['ancestor', 'partner'],
          children: {'descendant': 'birth'},
        ),
      );
      person('without dates');
      final original = atlas.toJson().toString();
      final plan = TreePlan(atlas, null), p = plan.points;
      expect(p.keys, unorderedEquals(atlas.people.keys));
      expect(plan.familyLines, hasLength(3));
      expect(p['ancestor']!.dy, p['partner']!.dy);
      expect(p['ancestor']!.dy, lessThan(p['descendant']!.dy));
      expect(p['grandmother']!.dy - p['ancestor']!.dy, greaterThan(3 * yStep));
      for (var i = 0; i < 16; i++) {
        expect(p['other$i']!.dy, p['grandmother']!.dy);
      }
      expect(p['child']!.dy, greaterThan(p['grandmother']!.dy));
      expect(p['grandchild']!.dy, greaterThan(p['child']!.dy));
      expect(atlas.toJson().toString(), original);

      // Focus and surname filters still lay out just the selected relatives.
      final focus = TreePlan(atlas, {
        'ancestor',
        'descendant',
        'grandmother',
        'child',
      });
      expect(focus.points['ancestor']!.dy, focus.points['grandmother']!.dy);
      expect(
        focus.points['descendant']!.dy - focus.points['ancestor']!.dy,
        yStep,
      );
    },
  );

  test('Years order siblings and branches even within a connected tree', () {
    final atlas = Atlas('Test');
    for (final (id, birth) in [
      ('parent', '1820'),
      ('older', '1840'),
      ('younger', '1879'),
      ('spouse', '1873'),
      ('undated', ''),
      ('youngest', '1922'),
    ]) {
      atlas.people[id] = Person(id, id, '', events: [event('BIRT', birth)]);
    }
    atlas.families.addAll([
      Family(
        'siblings',
        ['parent'],
        children: {'younger': 'birth', 'older': 'birth'},
      ),
      Family(
        'partners',
        ['younger', 'spouse'],
        children: {'undated': 'adopted'},
      ),
      Family('last', ['undated'], children: {'youngest': 'birth'}),
    ]);
    final plan = TreePlan(atlas, null);
    double y(String id) => plan.points[id]!.dy;
    expect(y('older'), lessThan(y('younger')));
    expect(y('younger'), y('spouse'));
    for (final family in atlas.families) {
      for (final parent in family.parents) {
        for (final child in family.children.keys) {
          expect(y(parent) + cardHeight, lessThan(y(child)));
        }
      }
    }
    final cards = [
      for (final p in plan.points.values) p & const Size(cardWidth, cardHeight),
    ];
    for (final (i, card) in cards.indexed) {
      expect(cards.skip(i + 1).any(card.overlaps), isFalse);
    }
    for (final line in plan.familyLines) {
      for (final part in line.path.computeMetrics()) {
        final ends = Rect.fromPoints(
          part.getTangentForOffset(0)!.position,
          part.getTangentForOffset(part.length)!.position,
        ).inflate(.1);
        expect(cards.any((card) => card.deflate(1).overlaps(ends)), isFalse);
      }
    }
  });

  test(
    'Death, baptism and marriage can place households without a birth date',
    () {
      final atlas = Atlas('Test');
      for (final id in ['death', 'baptism', 'bride', 'groom', 'living']) {
        atlas.people[id] = Person(id, id, '');
      }
      atlas.people['death']!.events.add(event('DEAT', '1809'));
      atlas.people['baptism']!.events.add(event('CHR', '1744'));
      atlas.people['living']!.events.add(event('BIRT', '1942'));
      atlas.families.add(Family('married', ['bride', 'groom'], date: '1880'));
      final p = TreePlan(atlas, null).points;
      expect(p['death']!.dy, p['baptism']!.dy);
      expect(p['groom']!.dy, p['bride']!.dy);
      expect(p['bride']!.dy, greaterThan(p['baptism']!.dy));
      expect(p['bride']!.dy, lessThan(p['living']!.dy));
    },
  );
}
