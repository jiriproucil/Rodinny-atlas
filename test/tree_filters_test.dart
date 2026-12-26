import 'dart:io';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Death display honours negative records and burial without a death date',
    () {
      final denied = event('DEAT', '1901')..['value'] = 'N';
      final p = Person('p', 'Test', '', events: [denied]);
      expect(p.isDeceased, isFalse);
      expect(p.years, '… – …');
      p.events.add(event('BURI', '1971'));
      expect(p.years, '… – †');
      final confirmed = event('DEAT', '1970');
      p.events.add(confirmed);
      expect(p.death, same(confirmed));
      expect(p.years, '… – 1970');
    },
  );

  testWidgets('Edit, clear and reopen death dates without losing evidence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('atlas-death-');
    final vault = Vault(dir)..setPref('locale', 'cs');
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    final data = demonstration(false);
    final original = data.people['p4']!.death!
      ..addAll({
        'place': 'Praha',
        'citations': ['c1'],
        'datePhrase': 'po žních',
      });
    final second = event('DEAT', '1955');
    data.people['p4']!.events.add(second);
    final project = vault.create(Transfer(data, 'test'));
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    Future<void> tap(Finder item) async {
      await tester.ensureVisible(item);
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    final date = find.widgetWithText(
      TextFormField,
      'Datum úmrtí (i přibližné)',
    );
    final checkbox = find.widgetWithText(CheckboxListTile, 'Zemřel/a');
    bool checked() => tester.widget<CheckboxListTile>(checkbox).value!;
    Future<void> setDate(String value) async {
      await tester.ensureVisible(date);
      await tester.enterText(date, value);
    }

    await tap(find.text('Osoby').first);
    await tester.enterText(find.byType(TextField), 'František');
    await tester.pumpAndSettle();
    await tap(find.text('František Novotný'));
    await tap(find.byTooltip('Upravit'));
    expect(tester.widget<TextFormField>(date).controller!.text, '1954');
    expect(checked(), isTrue);
    expect(tester.widget<CheckboxListTile>(checkbox).onChanged, isNull);
    await setDate('ABT 1953');
    await tap(find.text('Uložit'));
    expect(vault.open(project).people['p4']!.death, {
      ...original,
      'date': 'ABT 1953',
    });
    await tap(find.byTooltip('Upravit'));
    await setDate('');
    await tap(find.text('Uložit'));
    final saved = vault.open(project).people['p4']!;
    expect(saved.death, {...original, 'date': ''});
    expect(saved.events.last, second);
    expect(saved.isDeceased, isTrue);
    await tap(find.byTooltip('Zavřít'));
    await tap(find.text('Přidat osobu'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Jméno'),
      'Leona',
    );
    await tap(checkbox);
    await tap(find.text('Uložit'));
    final added = vault
        .open(project)
        .people
        .values
        .singleWhere((p) => p.name == 'Leona');
    expect(added.events.single, containsPair('occurred', true));
    expect(added.years, '… – †');
    for (final v7 in [false, true]) {
      final ged = writeGed(
        vault.open(project),
        v7: v7,
        bytes: (_) => throw StateError('No media'),
      );
      final imported = readExchange(
        ged,
        'people.ged',
      ).atlas.people.values.singleWhere((p) => p.name == 'Leona');
      expect(imported.death?['occurred'], isTrue);
      expect(imported.death?['date'], isEmpty);
    }
    await tester.enterText(find.byType(TextField), 'Leona');
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(ListTile, 'Leona'));
    await tap(find.byTooltip('Upravit'));
    expect(checked(), isTrue);
    expect(tester.widget<TextFormField>(date).controller!.text, isEmpty);
    await tap(checkbox);
    await setDate('2001');
    await tester.pump();
    expect(checked(), isTrue);
    await tap(find.text('Uložit'));
    expect(vault.open(project).people[added.id]!.years, '… – 2001');
    await tap(find.byTooltip('Upravit'));
    await setDate('');
    expect(checked(), isTrue);
    await tap(checkbox);
    await tap(find.text('Zrušit'));
    expect(vault.open(project).people[added.id]!.years, '… – 2001');
    await tap(find.byTooltip('Upravit'));
    await tap(checkbox);
    await tap(find.text('Uložit'));
    expect(vault.open(project).people[added.id]!.isDeceased, isFalse);
  });

  for (final width in [360.0, 1150.0]) {
    testWidgets(
      'Filter by current and birth surnames and dim cards at width $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final data = Atlas('Test');
        data.people.addAll({
          'a': Person(
            'a',
            'Jan',
            'Novák',
            events: [event('DEAT', '')..['occurred'] = true],
          ),
          'b': Person('b', 'Eva', 'Jiná', maiden: 'Nováková'),
          'c': Person('c', 'Pavel', 'Malý'),
          'd': Person(
            'd',
            'Petr',
            'Novák',
            maiden: 'NOVÁK',
            events: [event('BURI', '1986')],
          ),
          'e': Person('e', 'Jana', 'Novak'),
        });
        data.families.addAll([
          Family('house', ['a', 'b'], children: {'c': 'adopted'}),
          Family('other', ['a', 'e'], children: {'d': 'birth'}),
        ]);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TreeView(
                data: data,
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
        Future<void> tap(Finder item) async {
          await tester.tap(item);
          await tester.pumpAndSettle();
        }

        final plan = tree.plan, camera = tree.camera.value.clone();
        await tap(find.text('Ztlumit zemřelé'));
        expect(tree.plan, same(plan));
        expect(tree.camera.value, camera);
        Finder faded(String name) => find.ancestor(
          of: find.text(name),
          matching: find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity == .45,
          ),
        );
        expect(faded('Jan Novák'), findsOneWidget);
        expect(faded('Petr Novák'), findsOneWidget);
        expect(faded('Eva Jiná'), findsNothing);
        final bySurname = find.widgetWithText(ChoiceChip, 'Podle příjmení');
        await tap(bySurname);
        final option = find.widgetWithText(CheckboxListTile, 'Novák');
        expect(
          find.descendant(of: option, matching: find.text('2')),
          findsOneWidget,
        );
        if (width < 400) {
          tester.view.viewInsets = const FakeViewPadding(bottom: 300);
          await tester.pumpAndSettle();
        }
        await tester.enterText(find.byType(TextField), 'nenalezeno');
        await tester.pumpAndSettle();
        expect(find.text('Žádné odpovídající příjmení.'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'novak');
        await tester.pumpAndSettle();
        await tester.ensureVisible(option);
        await tap(option);
        await tap(find.text('Zobrazit'));
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
        expect(tree.plan.points.keys, unorderedEquals(['a', 'd']));
        expect(faded('Jan Novák'), findsOneWidget);
        await tap(find.text('Jan Novák'));
        expect(tree.focus, 'a');
        await tap(find.byTooltip('Zpět'));
        expect(tree.plan.points.keys, unorderedEquals(['a', 'd']));
        await tap(bySurname);
        expect(tester.widget<CheckboxListTile>(option).value, isTrue);
        await tester.enterText(find.byType(TextField), 'ova');
        await tester.pumpAndSettle();
        await tap(find.text('Nováková'));
        await tap(find.text('Zobrazit'));
        expect(tree.plan.points.keys, unorderedEquals(['a', 'b', 'd']));
        expect(faded('Petr Novák'), findsOneWidget);
        await tap(find.text('Celý rodokmen'));
        expect(tree.plan.points.length, 5);
        await tap(find.text('Ztlumit zemřelé'));
        expect(faded('Jan Novák'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
