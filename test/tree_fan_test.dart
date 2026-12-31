import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:family_atlas/tree_ancestry.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<TreeViewState> _show(
  WidgetTester t,
  Atlas data, {
  ValueChanged<String>? details,
  ValueChanged<String>? actions,
  bool phone = false,
}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = phone ? const Size(360, 780) : const Size(1200, 800);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TreeView(
          data: data,
          en: true,
          onPerson: details ?? (_) {},
          onActions: actions ?? (_) {},
          onNew: () {},
          onLinkFamily: () {},
          phoneActions: phone
              ? (
                  menu: () {},
                  projects: () {},
                  search: () {},
                  relationship: () {},
                  pdf: null,
                )
              : null,
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return t.state<TreeViewState>(find.byType(TreeView));
}

Future<void> _tap(WidgetTester t, Finder target) async {
  expect(target.hitTestable(), findsOneWidget);
  await t.tap(target);
  await t.pumpAndSettle();
}

// Number each person's father and mother 2n and 2n+1 respectively.
Atlas _completeFan() {
  final data = Atlas('Ten generations');
  for (var n = 1; n < 2048; n++) {
    final id = 'p$n';
    data.people[id] = Person(id, 'A$n', 'Test', sex: n.isEven ? 'M' : 'F');
    if (n < 1024) {
      final father = 2 * n, mother = father + 1;
      data.families.add(
        Family('f$n', ['p$father', 'p$mother'], children: {id: 'birth'}),
      );
    }
  }
  return data;
}

void main() {
  test('All 1,024 ancestors have distinct wedges in the tenth ring', () {
    final data = _completeFan();
    final ancestry = TreeAncestry(data);
    final nine = FanPlan(ancestry, 'p1', rings: 9);
    expect(nine.depthShown, 9);
    expect(nine.more, isTrue);
    final ten = FanPlan(ancestry, 'p1', rings: 10);
    expect(ten.depthShown, 10);
    expect(ten.people, hasLength(2047));
    expect(ten.more, isFalse);
    final outer = ten.sectors.where((s) => s.depth == 10).toList();
    expect(outer, hasLength(1024));
    for (final (i, sector) in outer.indexed) {
      expect(sector.path.contains(sector.label), isTrue);
      expect(
        sector.path.contains(outer[(i + 1) % outer.length].label),
        isFalse,
      );
      expect(sector.labelHeight * ten.maxScale, greaterThan(18));
    }
    for (final side in ParentSide.values) {
      final line = FanPlan(ancestry, 'p1', rings: 10, side: side);
      expect(line.people, hasLength(11));
      expect(line.depthShown, 10);
      expect(
        line.sectors.last.id,
        side == ParentSide.paternal ? 'p1024' : 'p2047',
      );
    }
    data.people['older'] = Person('older', 'Older', 'Test');
    data.families.add(Family('f1024', ['older'], children: {'p1024': 'birth'}));
    final more = FanPlan(TreeAncestry(data), 'p1', rings: 11);
    expect(more.depthShown, 10);
    expect(more.more, isTrue);
    expect(more.people, isNot(contains('older')));
  });

  testWidgets(
    'A dense fan opens the tenth generation and reveals labels on zoom',
    (t) async {
      final data = _completeFan();
      final tree = await _show(t, data);
      await _tap(t, find.text('Fan'));
      expect(tree.focus, 'p1');
      expect(find.text('Ancestor generations · 5+'), findsOneWidget);
      await _tap(t, find.byTooltip('Ancestor generations'));
      final ten = find.widgetWithText(CheckedPopupMenuItem<int>, '10');
      await t.ensureVisible(ten);
      await t.pumpAndSettle();
      await _tap(t, ten);
      expect(find.text('Ancestor generations · 10'), findsOneWidget);
      final plan = FanPlan(TreeAncestry(data), 'p1', rings: 10);
      final person = plan.sectors.firstWhere((s) => s.id == 'p1536');
      final point = plan.center + person.label;
      final label = find.text('A1536 Test');
      expect(label, findsNothing);
      final viewport = t.getTopLeft(find.byType(InteractiveViewer));
      await t.tapAt(
        viewport + MatrixUtils.transformPoint(tree.camera.value, point),
      );
      await t.pumpAndSettle();
      expect(tree.focus, 'p1536');
      await _tap(t, find.byTooltip('Back'));
      expect(tree.focus, 'p1');
      tree.move(1, point);
      tree.zoom(20);
      await t.pumpAndSettle();
      expect(tree.camera.value.getMaxScaleOnAxis(), plan.maxScale);
      await _tap(t, label);
      expect(tree.focus, 'p1536');
      expect(t.takeException(), isNull);
    },
  );

  test(
    'Fan follows all recorded paths and keeps shared ancestors on both sides',
    () {
      final data = demonstration(false);
      data.families.add(Family('shared', ['p0'], children: {'p11': 'birth'}));
      final ancestry = TreeAncestry(data);
      final chart = FanPlan(ancestry, 'p12', rings: 5);
      expect(chart.people, ancestry.ancestors('p12'));
      expect(chart.depthShown, 4);
      expect(chart.more, isFalse);
      expect(
        chart.sectors.where((s) => s.id == 'p0').map((s) => s.branch),
        ParentSide.values,
      );
      for (final s in chart.sectors) {
        expect(s.path.contains(s.label), isTrue);
        expect(chart.sectors.where((other) => other.path.contains(s.label)), [
          s,
        ]);
        expect(
          (Offset.zero & chart.size).contains(chart.center + s.label),
          isTrue,
        );
      }
      expect(FanPlan(ancestry, 'p9', rings: 1).sectors.map((s) => s.id), [
        'p6',
        'p4',
        'p5',
      ]);
      for (final side in ParentSide.values) {
        final filtered = FanPlan(ancestry, 'p12', rings: 5, side: side);
        expect(filtered.people, ancestry.ancestors('p12', side));
        expect(filtered.sectors.map((s) => s.branch), everyElement(side));
        expect(
          filtered.sectors.map((s) => s.id),
          side == ParentSide.paternal ? ['p11', 'p0'] : ['p10', 'p8', 'p14'],
        );
      }
    },
  );

  test('Generation limit and cycles stop only the affected paths', () {
    final data = demonstration(false);
    data.families.add(Family('loop', ['p12'], children: {'p11': 'birth'}));
    final chart = FanPlan(TreeAncestry(data), 'p12', rings: 2);
    expect(chart.people, {'p12', 'p10', 'p11', 'p7', 'p8'});
    expect(chart.more, isTrue);
    expect(chart.sectors.map((s) => s.id), isNot(contains('p12')));
    final empty = FanPlan(TreeAncestry(data), 'p0', rings: 5);
    expect(empty.people, {'p0'});
    expect(empty.sectors, isEmpty);
    expect(empty.more, isFalse);
  });

  testWidgets(
    'Fan can change the root, open a card and restore zoom and tree',
    (t) async {
      String? details, actions;
      final tree = await _show(
        t,
        demonstration(true),
        details: (id) => details = id,
        actions: (id) => actions = id,
      );
      final original = tree.camera.value.clone();
      await _tap(t, find.text('Fan'));
      expect(tree.focus, 'p12');
      expect(find.text('Ancestor generations · 4'), findsOneWidget);
      expect(
        find.byTooltip('Tree overview · tap or drag to navigate'),
        findsNothing,
      );
      await _tap(t, find.text('Eva Dvořáková'));
      expect(details, 'p12');
      await t.longPress(find.text('Karel Novotný'));
      await t.pumpAndSettle();
      expect(actions, 'p7');
      expect(tree.focus, 'p12');
      await _tap(t, find.byTooltip('Zoom in'));
      final zoom = tree.camera.value.clone();
      await _tap(t, find.text('Alena Novotná'));
      expect(tree.focus, 'p10');
      expect(find.text('Pavel Dvořák'), findsNothing);
      await _tap(t, find.byTooltip('Back'));
      expect(tree.focus, 'p12');
      expect(tree.camera.value, zoom);
      await _tap(t, find.text('Tree'));
      expect(tree.focus, isNull);
      expect(tree.camera.value, original);
      expect(tree.plan.points, hasLength(17));
    },
  );

  testWidgets('Switching views preserves the starting person and direct line', (
    t,
  ) async {
    final tree = await _show(t, demonstration(true));
    tree.select('p10');
    await t.pumpAndSettle();
    await _tap(t, find.text('Paternal line'));
    expect(tree.plan.points.keys.toSet(), {'p10', 'p7', 'p4', 'p0'});
    expect(find.byType(Switch), findsNothing);
    await _tap(t, find.text('Fan'));
    expect(tree.focus, 'p10');
    expect(find.text('Jan Novotný'), findsOneWidget);
    expect(find.text('Anna Svobodová'), findsNothing);
    expect(find.text('Růžena Vacková'), findsNothing);
    await _tap(t, find.text('Maternal line'));
    expect(find.byType(Switch), findsNothing);
    expect(find.text('Kateřina Bílá'), findsOneWidget);
    expect(find.text('Antonín Vacek'), findsNothing);
    expect(find.text('Jan Novotný'), findsNothing);
    await _tap(t, find.text('Tree'));
    expect(tree.plan.points.keys.toSet(), {'p10', 'p8', 'p14'});
    await _tap(t, find.byTooltip('Back'));
    expect(find.text('Ancestor generations · 2'), findsOneWidget);
    await _tap(t, find.text('Maternal line'));
    expect(find.text('Antonín Vacek'), findsOneWidget);
    expect(find.text('Jan Novotný'), findsOneWidget);
    await _tap(t, find.text('Paternal line'));
    expect(find.text('Jan Novotný'), findsOneWidget);
    expect(find.text('Anna Svobodová'), findsNothing);
    expect(find.text('Kateřina Bílá'), findsNothing);
    tree.select('p0');
    await t.pumpAndSettle();
    expect(find.text('No father recorded.'), findsOneWidget);
    await _tap(t, find.text('Paternal line'));
    expect(find.text('No parents recorded.'), findsOneWidget);
    final remaining = Atlas('Test')..people['a'] = Person('a', 'Robin', '');
    await _show(t, remaining);
    expect(tree.focus, isNull);
    expect(find.text('Robin').hitTestable(), findsOneWidget);
  });

  testWidgets('Fan depth, navigation and rotation on a narrow phone', (
    t,
  ) async {
    final tree = await _show(t, demonstration(true), phone: true);
    await _tap(t, find.byTooltip('Tree options'));
    await _tap(t, find.text('Fan'));
    expect(find.text('2+'), findsOneWidget);
    expect(find.text('František Novotný'), findsNothing);
    await _tap(t, find.byTooltip('Ancestor generations'));
    await _tap(t, find.widgetWithText(CheckedPopupMenuItem<int>, '4'));
    expect(find.text('František Novotný'), findsOneWidget);
    t.view.physicalSize = const Size(780, 360);
    await t.pumpAndSettle();
    await _tap(t, find.text('Jan Novotný'));
    expect(tree.focus, 'p0');
    expect(find.text('No parents recorded.'), findsOneWidget);
    await _tap(t, find.byTooltip('Back'));
    expect(tree.focus, 'p12');
    expect(find.text('Ancestor generations · 4'), findsOneWidget);
    await _tap(t, find.byTooltip('Back'));
    expect(find.text('Ancestor generations · 2+'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'Large text scale uses compact generation count without overlapping zoom controls',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await _show(t, demonstration(true));
      t.view.physicalSize = const Size(620, 800);
      await t.pumpAndSettle();
      await _tap(t, find.text('Fan'));
      final generations = t.getRect(find.byTooltip('Ancestor generations'));
      final zoomOut = t.getRect(find.byTooltip('Zoom out'));
      expect(generations.right, lessThan(zoomOut.left));
      expect(t.takeException(), isNull);
    },
  );
}
