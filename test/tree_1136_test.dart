import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Atlas _sample({int count = 30}) {
  final data = Atlas('Test')..projectIdentity = 'same';
  for (var i = 0; i < count; i++) {
    data.people['p$i'] = Person(
      'p$i',
      'Jan $i',
      'Test',
      events: [event('BIRT', '1900')],
    );
  }
  return data;
}

Future<TreeViewState> _show(WidgetTester tester, Atlas data) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TreeView(
          data: data,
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
  testWidgets('Back follows the same card after editing its branch', (
    tester,
  ) async {
    final tree = await _show(tester, _sample());
    tree.move(1.2, tree.plan.points['p15']! + const Offset(111, 40));
    await tester.pumpAndSettle();
    final name = find.text('Jan 15 Test');
    final before = tester.getCenter(name);
    tree.select('p15');
    await tester.pumpAndSettle();
    final changed = _sample();
    changed.people['p15']!.birth!['date'] = '1690';
    await _show(tester, changed);
    tree.back();
    await tester.pumpAndSettle();
    expect(name.hitTestable(), findsOneWidget);
    expect(tester.getCenter(name), offsetMoreOrLessEquals(before));
    expect(tree.camera.value.getMaxScaleOnAxis(), closeTo(1.2, 1e-6));
  });

  testWidgets('Back keeps the whole tree fitted after growth and rotation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tree = await _show(tester, _sample(count: 8));
    tree.fit();
    await tester.pumpAndSettle();
    tree.select('p3');
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(360, 780);
    await _show(tester, _sample());
    tree.back();
    await tester.pumpAndSettle();
    final bounds = MatrixUtils.transformRect(
      tree.camera.value,
      Offset.zero & tree.plan.size,
    );
    final frame = Offset.zero & tree.frame;
    expect(frame.contains(bounds.topLeft), isTrue);
    expect(frame.contains(bounds.bottomRight), isTrue);
    expect(bounds.center, offsetMoreOrLessEquals(frame.center));
  });
}
