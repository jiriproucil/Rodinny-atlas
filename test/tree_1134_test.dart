import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Atlas _sample() {
  final atlas = Atlas('Test')..projectIdentity = 'project';
  for (var i = 0; i < 30; i++) {
    atlas.people['p$i'] = Person(
      'p$i',
      'Jan $i',
      'Test',
      events: [event('BIRT', '1880')],
    );
  }
  return atlas;
}

Future<TreeViewState> _show(WidgetTester tester, Atlas atlas) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TreeView(
          data: atlas,
          en: true,
          onPerson: (_) {},
          onActions: (_) {},
          onNew: () {},
          onLinkFamily: () {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return tester.state<TreeViewState>(find.byType(TreeView));
}

void main() {
  test('Numeric time zone offsets are not years in the whole tree', () {
    final atlas = _sample();
    for (final (i, date) in [
      '1920-03-03T11:40:00.123+0100',
      '1920-03-03 11:40:00 -0530',
      '1920-03-03T11:40+0200',
      'BET 1919 AND 1921',
    ].indexed) {
      atlas.people['p$i']!.birth!['date'] = date;
    }
    final points = TreePlan(atlas, null).points;
    expect(points['p3']!.dy, greaterThan(points['p4']!.dy));
    for (var i = 0; i < 3; i++) {
      expect(points['p$i']!.dy, points['p3']!.dy);
    }
  });

  testWidgets(
    'Rotating a phone leaves the zoomed overview on the same person',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final tree = await _show(tester, _sample());
      final center = tree.plan.points['p22']! + const Offset(100, 36);
      tree.move(1.3, center);
      await tester.pumpAndSettle();
      for (final size in [const Size(780, 360), const Size(360, 780)]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        expect(tree.camera.value.getMaxScaleOnAxis(), closeTo(1.3, 1e-6));
        expect(
          tree.camera.toScene(tree.frame.center(Offset.zero)),
          offsetMoreOrLessEquals(center),
        );
        expect(find.text('Jan 22 Test').hitTestable(), findsOneWidget);
      }
    },
  );

  testWidgets('An overview fitted to the screen stays fitted after rotation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tree = await _show(tester, _sample());
    tree.fit();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 780);
    await tester.pumpAndSettle();
    final bounds = MatrixUtils.transformRect(
      tree.camera.value,
      Offset.zero & tree.plan.size,
    );
    final screen = Offset.zero & tree.frame;
    expect(screen.contains(bounds.topLeft), isTrue);
    expect(screen.contains(bounds.bottomRight), isTrue);
    expect(bounds.center, offsetMoreOrLessEquals(screen.center));
  });

  testWidgets(
    'Editing a date keeps the viewed card even when it changes rows',
    (tester) async {
      final tree = await _show(tester, _sample());
      tree.move(1, tree.plan.points['p15']! + const Offset(100, 36));
      await tester.pumpAndSettle();
      final name = find.text('Jan 15 Test');
      final before = tester.getCenter(name);
      final changed = _sample();
      changed.people['p15']!.birth!['date'] = '1690';
      await _show(tester, changed);
      expect(name.hitTestable(), findsOneWidget);
      expect(tester.getCenter(name), offsetMoreOrLessEquals(before));
    },
  );
}
