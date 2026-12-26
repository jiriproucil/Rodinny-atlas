import 'dart:io';

import 'package:family_atlas/forms.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Vault> _start(WidgetTester t) async {
  final dir = Directory.systemTemp.createTempSync('atlas-ui-1134-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  t.view.physicalSize = const Size(780, 750);
  t.view.devicePixelRatio = 1;
  final data = Atlas('Test')
    ..people['a'] = Person('a', 'Anna', '', sex: 'legacy')
    ..people['b'] = Person('b', 'Boris', '')
    ..sources.add({'id': 'book', 'title': 'Matrika'})
    ..journal.add({'id': 'note', 'title': 'Matriky v archivu'});
  vault.create(Transfer(data, 'test')..attach('Matrika.png', [1, 2]));
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  await _tap(t, find.byTooltip('Nabídka'));
  return vault;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.hitTestable().first);
  await t.pumpAndSettle();
}

void main() {
  for (final (tab, files, hint, result) in [
    ('Prameny', false, 'Hledat v katalogu', 'Matrika'),
    ('Prameny', true, 'Soubor, popis, osoba nebo pramen', 'Matrika.png'),
    ('Badatelský deník', false, 'Hledat v deníku', 'Matriky v archivu'),
  ]) {
    testWidgets('Search fits above the landscape keyboard ($hint)', (t) async {
      await _start(t);
      await _tap(t, find.text(tab));
      if (files) await _tap(t, find.text('Soubory'));
      final search = find.widgetWithText(TextFormField, hint);
      await t.enterText(search, 'matr');
      t.view.physicalSize = const Size(780, 360);
      t.view.viewInsets = const FakeViewPadding(bottom: 190);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(search.hitTestable(), findsOneWidget);
      expect(t.testTextInput.isVisible, isTrue);
      expect(find.text(result).hitTestable(), findsOneWidget);
      await t.enterText(search, 'matrik');
      await t.pumpAndSettle();
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.text('matrik'), findsOneWidget);
      expect(find.text(result).hitTestable(), findsOneWidget);
    });
  }

  testWidgets('Media save conflict keeps the caption and selected people', (
    t,
  ) async {
    final vault = await _start(t);
    await _tap(t, find.text('Prameny'));
    await _tap(t, find.text('Soubory'));
    await _tap(t, find.byTooltip('Přiřadit osoby'));
    await t.enterText(
      find.widgetWithText(TextFormField, 'Popis souboru (nepovinný)'),
      'Rozpracovaný popis',
    );
    await _tap(t, find.widgetWithText(CheckboxListTile, 'Anna'));
    vault.appendJournalEntry(vault.current!, {
      'id': 'note2',
      'title': 'Souběžná změna',
    });
    await _tap(t, find.text('Uložit'));
    expect(find.text('Rozpracovaný popis'), findsOneWidget);
    expect(find.text('Vybrané (1)'), findsOneWidget);
    expect(find.textContaining('Projekt se mezitím změnil'), findsOneWidget);
    await _tap(t, find.text('Zrušit'));
    final saved = vault.open(vault.current!);
    expect(saved.media.single['caption'], isNull);
    expect(saved.people['a']!.media, isEmpty);
    expect(saved.journal.last['title'], 'Souběžná změna');
  });

  testWidgets('Editing a name preserves unrecognized legacy sex values', (
    t,
  ) async {
    final vault = await _start(t);
    await _tap(t, find.text('Osoby'));
    await _tap(t, find.widgetWithText(ListTile, 'Anna'));
    await _tap(t, find.byTooltip('Upravit'));
    await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'Ana');
    await _tap(t, find.text('Uložit'));
    final person = vault.open(vault.current!).people['a']!;
    expect(person.given, 'Ana');
    expect(person.sex, 'legacy');
  });

  testWidgets('A long confirmation fits above the keyboard', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(780, 360);
    t.view.viewInsets = const FakeViewPadding(bottom: 190);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    final result = confirm(
      t.element(find.byType(Scaffold)),
      (cs, _) => cs,
      'Sourozenec a rodič zároveň?',
      'Anna → Boris',
      action: 'Uložit obě vazby',
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.text('Anna → Boris').hitTestable(), findsOneWidget);
    await _tap(t, find.text('Uložit obě vazby'));
    expect(await result, isTrue);
  });

  test('Sibling edits cannot silently erase evidence of unnamed parents', () {
    final data = Atlas('Test')
      ..people['a'] = Person('a', 'Anna', '')
      ..people['b'] = Person('b', 'Boris', '')
      ..people['c'] = Person('c', 'Cyril', '')
      ..families.addAll([
        Family(
          'union',
          [],
          unnamedParents: true,
          date: '1899',
          children: {'a': 'adopted', 'b': 'birth'},
        ),
        Family('siblings', [], children: {'a': 'unknown', 'c': 'unknown'}),
      ]);
    final edit = PersonRelationships(data, 'a');
    edit.selected[RelativeRole.sibling]!.clear();
    final saved = edit.buildFamilies();
    expect(saved.single.toJson(), data.families.first.toJson());
    expect(edit.sharedParents(), {'b': <String>{}});
  });
}
