import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Atlas _family() {
  final data = Atlas('Test');
  for (final name in ['Anna', 'Boris', 'Cyril', 'Dana']) {
    data.people[name] = Person(name, name, '');
  }
  return data;
}

Future<Vault> _start(WidgetTester t, Atlas data) async {
  t.view.physicalSize = const Size(1400, 1150);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final dir = Directory.systemTemp.createTempSync('atlas-person-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });
  vault.create(Transfer(data, 'test'));
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  return vault;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.last);
  await t.pumpAndSettle();
  await t.tap(f.last);
  await t.pumpAndSettle();
}

Future<void> _profile(WidgetTester t) async {
  await _tap(t, find.text('Osoby').first);
  await _tap(t, find.widgetWithText(ListTile, 'Anna'));
}

void main() {
  testWidgets(
    'A legacy lower-case death denial keeps its evidence on confirmation',
    (t) async {
      final data = _family()
        ..sources.add({'id': 'book', 'title': 'Matrika'})
        ..citations.add({'id': 'ref', 'source': 'book'});
      final denied = {
        ...event('DEAT', '1901'),
        'value': ' n ',
        'citations': ['ref'],
      };
      data.people['Anna']!.events.add(denied);
      final vault = await _start(t, data);
      await _profile(t);
      await _tap(t, find.byTooltip('Upravit'));
      expect(find.textContaining('Původní zápis úmrtí popírá'), findsOneWidget);
      await t.enterText(
        find.widgetWithText(TextFormField, 'Datum úmrtí (i přibližné)'),
        '1910',
      );
      await _tap(t, find.text('Uložit'));
      final events = vault.open(vault.current!).people['Anna']!.events;
      expect(events, hasLength(2));
      expect(events.first, denied);
      expect(events.last['date'], '1910');
      expect(events.last['citations'], isEmpty);
    },
  );

  testWidgets(
    'Relationship picker can filter and select with a landscape keyboard open',
    (t) async {
      final vault = await _start(t, _family());
      await _profile(t);
      await _tap(t, find.byTooltip('Upravit'));
      await _tap(t, find.text('Rodinné vazby'));
      await _tap(t, find.text('Rodiče'));
      await t.enterText(
        find.widgetWithText(TextField, 'Hledat osobu'),
        'Boris',
      );
      t.view.physicalSize = const Size(780, 360);
      t.view.viewInsets = const FakeViewPadding(bottom: 190);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final boris = find.widgetWithText(CheckboxListTile, 'Boris');
      expect(boris.hitTestable(), findsOneWidget);
      await _tap(t, boris);
      await _tap(t, find.text('Hotovo'));
      await _tap(t, find.text('Uložit'));
      expect(vault.open(vault.current!).families.single.children, {
        'Anna': 'birth',
      });
    },
  );

  testWidgets(
    'A repeated marriage requires an explicit choice in Link a family',
    (t) async {
      final data = _family()
        ..families.addAll([
          Family('one', ['Anna', 'Boris'], date: '1900'),
          Family('two', ['Anna', 'Boris'], date: '1910'),
        ]);
      final vault = await _start(t, data);
      await _tap(t, find.byTooltip('Propojit rodinu'));
      await _tap(t, find.text('Rodič'));
      await _tap(t, find.text(data.people['Anna']!.pickerLabel));
      await _tap(t, find.widgetWithText(CheckboxListTile, 'Cyril'));
      final save = find.widgetWithText(FilledButton, 'Uložit (děti: 1)');
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      await _tap(
        t,
        find.widgetWithText(DropdownButtonFormField<String>, 'Rodina'),
      );
      await _tap(t, find.text('Rodina 2 · 1910'));
      await _tap(t, save);
      final saved = vault.open(vault.current!);
      expect(saved.families.first.children, isEmpty);
      expect(saved.families.last.children, {'Cyril': 'birth'});
    },
  );

  testWidgets(
    'Separate parent family cannot fall back to another existing family',
    (t) async {
      final data = _family()
        ..families.addAll([
          Family('one', ['Anna'], date: '1900', children: {'Boris': 'birth'}),
          Family('two', ['Anna'], children: {'Cyril': 'birth'}),
        ]);
      final vault = await _start(t, data);
      await _tap(t, find.byTooltip('Propojit rodinu'));
      await _tap(t, find.text('Rodič'));
      await _tap(t, find.text(data.people['Anna']!.pickerLabel));
      await _tap(t, find.text('Samostatná rodičovská vazba'));
      await _tap(t, find.text('Samostatná rodičovská vazba'));
      await _tap(t, find.widgetWithText(CheckboxListTile, 'Dana'));
      await _tap(t, find.text('Uložit (děti: 1)'));
      final saved = vault.open(vault.current!);
      expect(saved.families.singleWhere((f) => f.id == 'two').children, {
        'Cyril': 'birth',
      });
      expect(saved.families.singleWhere((f) => f.separateParentage).children, {
        'Dana': 'birth',
      });
    },
  );

  testWidgets(
    'A conflicting parental couple does not discard the new person draft',
    (t) async {
      final data = _family()
        ..families.add(
          Family(
            'siblings',
            [],
            children: {'Anna': 'unknown', 'Boris': 'unknown'},
          ),
        );
      final vault = await _start(t, data);
      await _tap(t, find.text('Přidat osobu'));
      await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'Eva');
      await _tap(t, find.text('Rodiče a sourozenci'));
      for (final name in ['Anna', 'Boris']) {
        await _tap(t, find.text('Přidat rodiče'));
        await _tap(t, find.text(data.people[name]!.pickerLabel));
      }
      await _tap(t, find.text('Uložit'));
      expect(find.text('Nová osoba'), findsOneWidget);
      expect(find.textContaining('Partner nemůže'), findsOneWidget);
      expect(find.text('Eva'), findsOneWidget);
      expect(vault.open(vault.current!).people, hasLength(4));
      await _tap(t, find.text('Zrušit'));
    },
  );

  testWidgets(
    'Event edits survive a concurrent change until the user cancels',
    (t) async {
      final data = _family();
      data.people['Anna']!.events.add(event('BIRT', '1870'));
      final vault = await _start(t, data);
      await _profile(t);
      await _tap(t, find.text('Narození · 1870'));
      await t.enterText(find.widgetWithText(TextFormField, 'Místo'), 'Kladno');
      vault.appendJournalEntry(vault.current!, {
        'id': 'log',
        'title': 'Externí změna',
      });
      await _tap(t, find.text('Uložit'));
      expect(find.text('Kladno'), findsOneWidget);
      expect(find.textContaining('Projekt se mezitím změnil'), findsOneWidget);
      await _tap(t, find.text('Zrušit'));
      final saved = vault.open(vault.current!);
      expect(saved.people['Anna']!.birthPlace, isEmpty);
      expect(saved.journal.single['title'], 'Externí změna');
    },
  );

  testWidgets(
    'Imported IDs cannot turn a citation link into an unlink command',
    (t) async {
      final data = _family()
        ..sources.add({'id': 'book', 'title': 'Kniha'})
        ..citations.addAll([
          {'id': 'ref', 'source': 'book', 'page': '1'},
          {'id': '__unlink:ref', 'source': 'book', 'page': '2'},
        ]);
      data.people['Anna']!.events.add({
        ...event('BIRT', '1870'),
        'citations': ['ref'],
      });
      final vault = await _start(t, data);
      await _profile(t);
      await _tap(t, find.byTooltip('Připojit citaci'));
      await _tap(t, find.text('Kniha · 2'));
      expect(vault.open(vault.current!).people['Anna']!.birth!['citations'], [
        'ref',
        '__unlink:ref',
      ]);
    },
  );

  testWidgets(
    'Imported person and family IDs do not collide with Create choices',
    (t) async {
      final data = _family()
        ..people['__new'] = Person('__new', 'Eva', '')
        ..families.add(Family('__new', ['Anna', 'Boris'], date: '1900'));
      final vault = await _start(t, data);
      await _profile(t);
      await _tap(t, find.byTooltip('Přidat dítě'));
      expect(find.text('＋ Založit novou osobu'), findsOneWidget);
      await _tap(t, find.text(data.people['__new']!.pickerLabel));
      await _tap(t, find.text('Anna + Boris · 1900'));
      await _tap(t, find.text('biologický vztah'));
      expect(vault.open(vault.current!).families.single.children, {
        '__new': 'birth',
      });
    },
  );
}
