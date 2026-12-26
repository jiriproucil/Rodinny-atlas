import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'A branch follows both direct lines and stops at partners’ other families',
    (tester) async {
      final atlas = Atlas('Test');
      final families = [
        Family('grandparents', ['G'], children: {'P': 'adopted'}),
        Family('parents', ['P', 'Q'], children: {'A': 'birth', 'B': 'birth'}),
        Family('half', ['P', 'R'], children: {'H': 'birth'}),
        Family('child', ['A'], children: {'C': 'birth'}),
        Family('other-parent', ['S'], children: {'C': 'birth'}),
        Family('second', ['A', 'T'], children: {'D': 'foster'}),
        Family('grandchild', ['C', 'U'], children: {'E': 'birth'}),
        Family('great-grandchild', ['E'], children: {'F': 'birth'}),
        Family('affinal', ['V'], children: {'U': 'birth'}),
        Family('sibling-only', [], children: {'A': 'birth', 'J': 'birth'}),
      ];
      for (final id in {
        'isolated',
        for (final f in families) ...f.parents,
        for (final f in families) ...f.children.keys,
      }) {
        atlas.people[id] = Person(id, id, '');
      }
      atlas.families.addAll(families);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TreeView(
              data: atlas,
              en: false,
              onPerson: (_) {},
              onActions: (_) {},
              onNew: () {},
              onLinkFamily: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      tree.fit();
      await tester.pumpAndSettle();
      await tester.tap(find.text('A').last);
      await tester.pumpAndSettle();
      expect(tree.focus, 'A');
      expect(tree.plan.points.keys, containsAll(['E', 'F', 'G']));
      expect(tree.plan.points.keys, isNot(contains('V')));
      await tester.tap(find.byTooltip('Sbalit větev'));
      await tester.pumpAndSettle();
      expect(
        tree.plan.points.keys,
        unorderedEquals([
          'A',
          'P',
          'Q',
          'B',
          'R',
          'H',
          'C',
          'S',
          'T',
          'D',
          'J',
        ]),
      );
      final camera = tree.camera.value.clone();
      final card = find
          .ancestor(of: find.text('A').first, matching: find.byType(Material))
          .first;
      await tester.tap(
        find.descendant(
          of: card,
          matching: find.byTooltip('Rozbalit předky a potomky'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tree.plan.points.keys,
        unorderedEquals([
          'A',
          'P',
          'Q',
          'B',
          'R',
          'H',
          'C',
          'S',
          'T',
          'D',
          'J',
          'G',
          'U',
          'E',
          'F',
        ]),
      );
      expect(
        tree.plan.familyLines.map((l) => l.family.id),
        unorderedEquals(
          families.where((f) => f.id != 'affinal').map((f) => f.id),
        ),
      );
      tree.expand('U');
      expect(tree.plan.points.keys, contains('V'));
      tree.expand('A');
      expect(tree.expanded, isEmpty);
      expect(tree.plan.points.keys, isNot(contains('V')));
      tree.back();
      tree.back();
      tree.back();
      expect(tree.camera.value, camera);
      tree.whole();
      tree.expand('A');
      expect(tree.plan.points.keys, containsAll(['F', 'G', 'S', 'J']));
      expect(tree.plan.points.keys, isNot(contains('V')));
      expect(tree.plan.points.keys, isNot(contains('isolated')));
    },
  );

  testWidgets(
    'One card tap reveals three namesakes and respects half-sibling parentage',
    (tester) async {
      final atlas = Atlas('Test');
      final line = ['oldest', 'middle', 'youngest'];
      for (final (i, id) in line.indexed) {
        atlas.people[id] = Person(
          id,
          'Jan',
          'Novák',
          events: [event('BIRT', '${1900 + i * 30}')],
        );
      }
      for (final id in ['wife', 'other', 'paternal', 'maternal']) {
        atlas.people[id] = Person(id, id, '');
      }
      atlas.families.addAll([
        Family('couple', ['oldest', 'wife'], children: {'middle': 'birth'}),
        Family('father', ['oldest'], children: {'paternal': 'birth'}),
        Family('mother', ['wife', 'other'], children: {'maternal': 'birth'}),
        Family('next', ['middle'], children: {'youngest': 'birth'}),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TreeView(
              data: atlas,
              en: false,
              onPerson: (_) {},
              onActions: (_) {},
              onNew: () {},
              onLinkFamily: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      tree.fit();
      await tester.pumpAndSettle();
      final before = tree.camera.value.clone();
      await tester.tap(find.text('1900 – …'));
      await tester.pumpAndSettle();
      expect(
        tree.plan.points.keys,
        unorderedEquals([...line, 'wife', 'paternal']),
      );
      expect(find.text('1960 – …').hitTestable(), findsOneWidget);
      final world = Rect.fromPoints(
        tree.camera.toScene(Offset.zero),
        tree.camera.toScene(tree.frame.bottomRight(Offset.zero)),
      );
      for (final id in line) {
        final point = tree.plan.points[id]!;
        expect(world.contains(point), isTrue);
        expect(
          world.contains(point + const Offset(cardWidth - 1, cardHeight - 1)),
          isTrue,
        );
      }
      await tester.tap(find.text('1930 – …'));
      await tester.pumpAndSettle();
      expect(
        tree.plan.points.keys,
        containsAll(['maternal', 'paternal', 'youngest']),
      );
      tree.back();
      expect(tree.focus, 'oldest');
      tree.back();
      expect(tree.focus, isNull);
      expect(tree.camera.value, before);
    },
  );

  test('A later founding couple sits above its child and shared partners stay adjacent', () {
    final atlas = Atlas('Test');
    for (final id in 'ABCDEFGH'.split('')) {
      atlas.people[id] = Person(id, id, '');
    }
    atlas.families.addAll([
      Family('root', ['A'], children: {'B': 'birth'}),
      Family('next', ['B'], children: {'C': 'birth'}),
      Family('end', ['C', 'D'], children: {'E': 'birth'}),
      Family('side', ['F', 'G'], children: {'D': 'birth'}),
      Family('second', ['C', 'H']),
    ]);
    final plan = TreePlan(atlas, null);
    final pos = plan.points;
    expect(pos['B']!.dy, pos['F']!.dy);
    expect(pos['D']!.dy, pos['C']!.dy);
    expect(
      (pos['D']!.dx - pos['C']!.dx) * (pos['H']!.dx - pos['C']!.dx),
      lessThan(0),
    );
    for (final (i, a) in pos.values.indexed) {
      for (final b in pos.values.skip(i + 1)) {
        expect(
          (a & const Size(cardWidth, cardHeight)).overlaps(
            b & const Size(cardWidth, cardHeight),
          ),
          isFalse,
        );
      }
    }
  });
}
