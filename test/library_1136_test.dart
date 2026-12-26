import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Vault> _start(WidgetTester t, Transfer transfer, String section) async {
  final dir = Directory.systemTemp.createTempSync('atlas-library-1136-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  vault.create(transfer);
  t.view.physicalSize = const Size(1400, 1100);
  t.view.devicePixelRatio = 1;
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  await _tap(t, find.text(section));
  return vault;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.hitTestable().first);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Editing an undated entry does not invent a search date', (
    t,
  ) async {
    final atlas = Atlas('Test')..journal.add({'id': 'j', 'title': 'Nález'});
    final vault = await _start(t, Transfer(atlas, 'test'), 'Badatelský deník');
    await _tap(t, find.text('Nález'));
    await _tap(t, find.text('Upravit zápis'));
    await t.enterText(
      find.widgetWithText(TextFormField, 'Poznámky'),
      'Doplněno',
    );
    await _tap(t, find.text('Uložit'));
    final entry = vault.open(vault.current!).journal.single;
    expect(entry['remarks'], 'Doplněno');
    expect(entry['date'] ?? '', isEmpty);
    await _tap(t, find.text('Nový zápis'));
    final date = t.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, 'Datum hledání'),
        matching: find.byType(TextField),
      ),
    );
    expect(
      date.controller!.text,
      DateTime.now().toIso8601String().substring(0, 10),
    );
  });

  testWidgets(
    'Editing a locator leaves the imported transcription and notes intact',
    (t) async {
      const text = '\n    Na počátku\n  druhý řádek\n';
      const note = '\uFEFF  Přípis na okraji  \n';
      final atlas = Atlas('Test')
        ..sources.add({'id': 's', 'title': 'Matrika'})
        ..citations.add({
          'id': 'c',
          'source': 's',
          'page': 'List 5',
          'text': text,
          'note': note,
        });
      final vault = await _start(t, Transfer(atlas, 'test'), 'Prameny');
      await _tap(t, find.text('Matrika'));
      await _tap(t, find.text('List 5'));
      await t.enterText(
        find.widgetWithText(
          TextFormField,
          'Strana, snímek nebo označení zápisu',
        ),
        '  List 6 ',
      );
      await _tap(t, find.text('Uložit'));
      final citation = vault.open(vault.current!).citations.single;
      expect(citation['page'], 'List 6');
      expect(citation['text'], text);
      expect(citation['note'], note);
    },
  );

  testWidgets(
    'File descriptions find the right sources and survive relinking',
    (t) async {
      const caption = '  Křest Anny  ';
      final atlas = Atlas('Test')..people['a'] = Person('a', 'Anna', '');
      final transfer = Transfer(atlas, 'test');
      final file = transfer.attach('scan.jpg', [1, 2]);
      atlas.media.single['caption'] = caption;
      atlas.sources.addAll([
        {
          'id': 's',
          'title': 'Kniha',
          'media': [file],
        },
        {'id': 's2', 'title': 'Opis'},
        {'id': 's3', 'title': 'Kronika'},
      ]);
      atlas.citations.add({
        'id': 'c',
        'source': 's2',
        'media': [file],
      });
      final vault = await _start(t, transfer, 'Prameny');
      await t.enterText(
        find.widgetWithText(TextFormField, 'Hledat v katalogu'),
        'krest anny',
      );
      await t.pumpAndSettle();
      expect(find.text('Kniha'), findsOneWidget);
      expect(find.text('Opis'), findsOneWidget);
      expect(find.text('Kronika'), findsNothing);
      await _tap(t, find.text('Kniha'));
      await _tap(t, find.byTooltip('Přiřadit osoby'));
      await _tap(t, find.widgetWithText(CheckboxListTile, 'Anna'));
      await _tap(t, find.text('Uložit'));
      final saved = vault.open(vault.current!);
      expect(saved.people['a']!.media, [file]);
      expect(saved.media.single['caption'], caption);
    },
  );
}
