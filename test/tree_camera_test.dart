import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Atlas _people(int count, {String project = 'original', bool older = false}) {
  final atlas = Atlas('Test')..projectIdentity = project;
  for (var i = 0; i < count; i++) {
    atlas.people['p$i'] = Person(
      'p$i',
      'Adam $i',
      'Novák',
      events: [event('BIRT', '1900')],
    );
  }
  if (older) {
    atlas.people['older'] = Person(
      'older',
      'Eva',
      'Nováková',
      events: [event('BIRT', '1872')],
    );
  }
  return atlas;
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
  testWidgets('Adding a generation keeps the nearest card at the same pixel', (
    tester,
  ) async {
    final tree = await _show(tester, _people(25));
    final before = tree.plan.points['p12']!;
    tree.move(.9, before + const Offset(150, 50));
    await tester.pumpAndSettle();
    final name = find.text('Adam 12 Novák');
    final location = tester.getCenter(name);
    // A partner beside the preceding card changes the horizontal offset of
    // some visible people but not others.
    final larger = _people(25, older: true);
    larger.people['partner'] = Person('partner', 'Jana', 'Nováková');
    larger.families.add(Family('pair', ['p11', 'partner']));
    await _show(tester, larger);
    expect(tree.plan.points['p12']!.dx, greaterThan(before.dx));
    expect(tree.plan.points['p12']!.dy, greaterThan(before.dy));
    expect(tree.camera.value.getMaxScaleOnAxis(), closeTo(.9, 1e-6));
    expect(tester.getCenter(name), offsetMoreOrLessEquals(location));
    expect(tree.focus, isNull);
  });

  testWidgets('A fitted overview still fits after adding people', (
    tester,
  ) async {
    final tree = await _show(tester, _people(8));
    tree.fit();
    await tester.pumpAndSettle();
    final scale = tree.camera.value.getMaxScaleOnAxis();
    await _show(tester, _people(25));
    expect(tree.camera.value.getMaxScaleOnAxis(), lessThan(scale));
    final bounds = MatrixUtils.transformRect(
      tree.camera.value,
      Offset.zero & tree.plan.size,
    );
    final frame = Offset.zero & tree.frame;
    expect(frame.contains(bounds.topLeft), isTrue);
    expect(frame.contains(bounds.bottomRight), isTrue);
    expect(bounds.center, offsetMoreOrLessEquals(frame.center));
  });

  testWidgets('Other projects do not inherit an anchor from a matching ID', (
    tester,
  ) async {
    final tree = await _show(tester, _people(25));
    tree.move(1, tree.plan.points['p12']! + const Offset(100, 36));
    await tester.pumpAndSettle();
    final camera = tree.camera.value.clone();
    await _show(tester, _people(25, older: true, project: 'another'));
    expect(tree.camera.value, camera);
  });

  testWidgets('Surname results stay fitted or anchored after edits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final tree = await _show(tester, _people(2, older: true));
    for (final label in ['By surname', 'Novák', 'Show']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(tree.plan.points.keys, unorderedEquals(['p0', 'p1']));

    await _show(tester, _people(25, older: true));
    expect(tree.plan.points, hasLength(25));
    final bounds = MatrixUtils.transformRect(
      tree.camera.value,
      Offset.zero & tree.plan.size,
    );
    final frame = Offset.zero & tree.frame;
    expect(frame.contains(bounds.topLeft), isTrue);
    expect(frame.contains(bounds.bottomRight), isTrue);

    final original = tree.plan.points['p12']!;
    tree.move(1.1, original + const Offset(100, 36));
    await tester.pumpAndSettle();
    final card = find.text('Adam 12 Novák');
    final location = tester.getCenter(card);
    final edited = _people(25, older: true);
    edited.people['p0']!.surname = 'Malý';
    await _show(tester, edited);
    expect(tree.plan.points, hasLength(24));
    expect(tree.plan.points['p12'], isNot(original));
    expect(tester.getCenter(card), offsetMoreOrLessEquals(location));
    expect(tree.camera.value.getMaxScaleOnAxis(), closeTo(1.1, 1e-6));
  });
}
