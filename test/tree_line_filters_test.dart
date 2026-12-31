import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<TreeViewState> _show(
  WidgetTester t,
  Atlas data, {
  bool en = false,
  bool phone = false,
  ThemeData? theme,
}) async {
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = phone ? const Size(320, 568) : const Size(1440, 900);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: TreeView(
          data: data,
          en: en,
          onPerson: (_) {},
          onActions: (_) {},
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
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Desktop toolbar keeps all view and filter controls on one row', (
    t,
  ) async {
    // Flutter's test font gives every character the width of a full square.
    // Use the bundled proportional face for the toolbar layout check.
    await t.runAsync(() async {
      final face = FontLoader('ToolbarTest')
        ..addFont(rootBundle.load('assets/fonts/PTSerif-Regular.ttf'));
      await face.load();
    });
    final tree = await _show(
      t,
      demonstration(false),
      theme: ThemeData(fontFamily: 'ToolbarTest'),
    );
    void checkRow() {
      expect(find.text('Propojit rodinu'), findsNothing);
      expect(find.byTooltip('Propojit rodinu'), findsNothing);
      expect(find.byType(Switch), findsNothing);
      final y = t.getCenter(find.text('Strom')).dy;
      var lastX = 0.0;
      for (final label in [
        'Strom',
        'Vějíř',
        'Celý strom',
        'Větev osoby',
        'Podle příjmení',
        'Otcovská linie',
        'Mateřská linie',
        'Ztlumit zemřelé',
      ]) {
        final item = find.text(label);
        expect(item.hitTestable(), findsOneWidget);
        final center = t.getCenter(item);
        expect(center.dy, closeTo(y, 4), reason: label);
        expect(center.dx, greaterThan(lastX), reason: label);
        lastX = center.dx;
      }
    }

    checkRow();
    await _tap(t, find.text('Otcovská linie'));
    expect(tree.plan.points.keys.toSet(), {'p12', 'p11'});
    checkRow();
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Clearing a line restores the previous overview and camera', (
    t,
  ) async {
    final tree = await _show(t, demonstration(false));
    tree.zoom(1.25);
    await t.pumpAndSettle();
    final original = tree.camera.value.clone();
    await _tap(t, find.text('Otcovská linie'));
    await _tap(t, find.text('Mateřská linie'));
    await _tap(t, find.text('Mateřská linie'));
    expect(tree.plan.points, hasLength(17));
    expect(tree.focus, isNull);
    expect(tree.camera.value, original);
    expect(tree.history, isEmpty);
  });

  testWidgets(
    'Each line filters immediately and Back restores the expanded branch',
    (t) async {
      final tree = await _show(t, demonstration(false));
      tree.select('p10');
      await t.pumpAndSettle();
      final original = tree.plan.points.keys.toSet();
      final camera = tree.camera.value.clone();
      expect(tree.expanded, {'p10'});
      await _tap(t, find.text('Otcovská linie'));
      expect(tree.focus, 'p10');
      final paternal = {'p10', 'p7', 'p4', 'p0'};
      expect(tree.plan.points.keys.toSet(), paternal);
      expect(find.byType(Switch), findsNothing);
      expect(tree.expanded, isEmpty);
      expect(find.byTooltip('Rozbalit předky a potomky'), findsNothing);
      expect(find.byTooltip('Sbalit větev'), findsNothing);
      tree.expand('p7');
      expect(tree.expanded, isEmpty);
      expect(tree.plan.points.keys.toSet(), paternal);
      await _tap(t, find.text('Mateřská linie'));
      expect(tree.plan.points.keys.toSet(), {'p10', 'p8', 'p14'});
      expect(find.byType(Switch), findsNothing);
      await _tap(t, find.byTooltip('Zpět'));
      expect(tree.plan.points.keys.toSet(), paternal);
      await _tap(t, find.byTooltip('Zpět'));
      expect(tree.expanded, {'p10'});
      expect(tree.plan.points.keys.toSet(), original);
      expect(tree.camera.value, camera);
      await _tap(t, find.text('Mateřská linie'));
      expect(tree.plan.points.keys.toSet(), {'p10', 'p8', 'p14'});
      await _tap(t, find.text('Mateřská linie'));
      expect(tree.focus, 'p10');
      expect(tree.plan.points.keys.toSet(), original);
      expect(tree.expanded, {'p10'});
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('Surname, root picker and Back preserve separate tree filters', (
    t,
  ) async {
    final data = demonstration(false);
    final tree = await _show(t, data);
    Future<void> surname(String name) async {
      await _tap(t, find.widgetWithText(ChoiceChip, 'Podle příjmení'));
      await t.enterText(find.byType(TextField), name);
      await t.pumpAndSettle();
      await _tap(t, find.widgetWithText(CheckboxListTile, name));
      await _tap(t, find.text('Zobrazit'));
    }

    await surname('Novotný');
    final namesakes = {'p0', 'p4', 'p7'};
    expect(tree.plan.points.keys.toSet(), namesakes);
    await _tap(t, find.text('Otcovská linie'));
    expect(tree.focus, 'p7');
    final paternal = {'p7', 'p4', 'p0'};
    expect(tree.plan.points.keys.toSet(), paternal);
    await _tap(t, find.byTooltip('Výchozí osoba'));
    await t.enterText(find.byType(TextField), 'Alena');
    await t.pumpAndSettle();
    await _tap(t, find.text(data.people['p10']!.pickerLabel));
    expect(tree.focus, 'p10');
    expect(tree.plan.points.keys.toSet(), {...paternal, 'p10'});
    await _tap(t, find.byTooltip('Zpět'));
    expect(tree.focus, 'p7');
    await surname('Vacek');
    expect(tree.plan.points.keys, ['p13']);
    await _tap(t, find.byTooltip('Zpět'));
    expect(tree.plan.points.keys.toSet(), paternal);
    await _tap(t, find.byTooltip('Zpět'));
    expect(tree.focus, isNull);
    expect(tree.plan.points.keys.toSet(), namesakes);
  });

  testWidgets(
    'Unknown sex never assigns a side and edits update the active line',
    (t) async {
      Atlas data(String sex) => Atlas('Family')
        ..people['a'] = Person('a', 'Robin', '', sex: sex)
        ..people['b'] = Person('b', 'Sam', '')
        ..families.add(Family('f', ['a'], children: {'b': 'birth'}));
      final tree = await _show(t, data('U'), en: true);
      await _tap(t, find.text('Paternal line'));
      expect(tree.plan.points.keys, ['b']);
      expect(find.text('No father recorded.'), findsOneWidget);
      await _tap(t, find.text('Maternal line'));
      expect(tree.plan.points.keys, ['b']);
      expect(find.text('No mother recorded.'), findsOneWidget);
      await _show(t, data('F'), en: true);
      expect(tree.plan.points.keys.toSet(), {'a', 'b'});
      expect(find.text('No mother recorded.'), findsNothing);
      final remaining = Atlas('Family')..people['a'] = Person('a', 'Robin', '');
      await _show(t, remaining, en: true);
      expect(tree.focus, isNull);
      expect(tree.plan.points.keys, ['a']);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Compact Android options retain the direct line across rotation',
    (t) async {
      final tree = await _show(t, demonstration(true), en: true, phone: true);
      Future<void> option(String label) async {
        await _tap(t, find.byTooltip('Tree options'));
        await _tap(t, find.text(label));
      }

      await option('Maternal line');
      expect(tree.focus, 'p12');
      final direct = {'p12', 'p10', 'p8', 'p14'};
      expect(tree.plan.points.keys.toSet(), direct);
      t.view.physicalSize = const Size(650, 320);
      await t.pumpAndSettle();
      expect(tree.plan.points.keys.toSet(), direct);
      expect(find.text('Tree · Maternal line'), findsOneWidget);
      await option('Paternal line');
      expect(tree.plan.points.keys.toSet(), {'p12', 'p11'});
      await _tap(t, find.byTooltip('Back'));
      expect(tree.plan.points.keys.toSet(), direct);
      await option('Whole tree');
      expect(tree.focus, isNull);
      expect(tree.plan.points.length, 17);
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
