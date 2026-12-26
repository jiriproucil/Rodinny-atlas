import 'dart:io';

import 'package:family_atlas/attachment_viewer.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.tap(target.hitTestable().first);
  await t.pumpAndSettle();
}

Future<Vault> _open(
  WidgetTester t,
  Transfer project, {
  bool phone = false,
}) async {
  final dir = Directory.systemTemp.createTempSync('atlas-all-files-');
  final vault = Vault(dir)..setPref('locale', phone ? 'en' : 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  vault.create(project);
  t.view.physicalSize = phone ? const Size(320, 568) : const Size(1280, 960);
  t.view.devicePixelRatio = 1;
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  if (phone) await _tap(t, find.byTooltip('Menu'));
  await _tap(t, find.text(phone ? 'All files' : 'Všechny soubory'));
  return vault;
}

Transfer _sample({bool journalOnly = false}) {
  final a = Atlas('Test');
  final project = Transfer(a, 'test');
  // The log and the shared library may store different records for the same bytes.
  final log = Transfer(Atlas(''), 'draft')..attach('List A.txt', [1]);
  project.blobs.addAll(log.blobs);
  a.journal.add({
    'id': 'log',
    'title': 'Pátrání',
    'subject': 'Větrný mlýn',
    'status': 'verified',
    'files': log.atlas.media,
  });
  if (journalOnly) return project;
  final shared = project.attach('List B.txt', [1]);
  final portrait = project.attach('Portrét.txt', [2]);
  final book = project.attach('Kniha.txt', [3]);
  project.attach('Volný.txt', [4]);
  a.media.last['caption'] = 'Záložní kopie';
  a.people['a'] = Person('a', 'Anna', 'Bílá')..media.addAll([shared, portrait]);
  a.sources.add({
    'id': 's',
    'title': 'Matrika',
    'media': [book],
  });
  a.citations.add({
    'id': 'c',
    'source': 's',
    'page': 'Snímek 42',
    'media': [shared],
  });
  return project;
}

void main() {
  testWidgets(
    'All files searches across records and previews only the results',
    (t) async {
      await _open(t, _sample());
      expect(find.text('List A.txt'), findsOneWidget);
      expect(find.text('List B.txt'), findsOneWidget);
      expect(find.textContaining('Pátrání'), findsOneWidget);
      expect(find.textContaining('Větrný mlýn'), findsOneWidget);
      expect(find.textContaining('Anna Bílá'), findsWidgets);
      expect(find.textContaining('Snímek 42'), findsOneWidget);
      expect(find.byTooltip('Uložit kopii'), findsWidgets);
      expect(find.byTooltip('Přiřadit osoby'), findsNothing);
      expect(find.byTooltip('Možnosti souboru'), findsNothing);

      final search = find.byType(TextField);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyF);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(search).focusNode!.hasFocus, isTrue);
      for (final (term, result) in [
        ('vetrny mlyn', 'List A.txt'),
        ('patrani', 'List A.txt'),
        ('snimek 42', 'List B.txt'),
        ('zalozni', 'Volný.txt'),
      ]) {
        await t.enterText(search, term);
        await t.pumpAndSettle();
        expect(find.text(result), findsOneWidget);
        expect(find.text('Portrét.txt'), findsNothing);
      }
      await t.enterText(search, 'list');
      await t.pumpAndSettle();
      await _tap(t, find.text('List B.txt'));
      Finder inViewer(String text) => find.descendant(
        of: find.byType(AttachmentViewer),
        matching: find.text(text),
      );
      expect(inViewer('2 / 2'), findsOneWidget);
      expect(inViewer('List B.txt'), findsOneWidget);
      expect(find.byTooltip('Smazat přílohu'), findsNothing);
      await _tap(t, find.byTooltip('Předchozí příloha'));
      expect(inViewer('List A.txt'), findsOneWidget);
      await _tap(t, find.byTooltip('Zavřít'));
      expect(find.text('Kniha.txt'), findsNothing);
    },
  );

  testWidgets(
    'Location separates journal records, shared links and unassigned files',
    (t) async {
      final project = _sample();
      await _open(t, project);
      for (final (label, names) in [
        ('Deník', ['List A.txt']),
        ('U osob', ['List B.txt', 'Portrét.txt']),
        ('U pramenů', ['List B.txt', 'Kniha.txt']),
        ('Nepřiřazené', ['Volný.txt']),
        (
          'Prameny → Soubory',
          ['List B.txt', 'Portrét.txt', 'Kniha.txt', 'Volný.txt'],
        ),
        (
          'Všechna umístění',
          ['List A.txt', 'List B.txt', 'Portrét.txt', 'Kniha.txt', 'Volný.txt'],
        ),
      ]) {
        await _tap(t, find.byTooltip('Umístění'));
        await _tap(
          t,
          find.descendant(
            of: find.byWidgetPredicate((w) => w is PopupMenuItem),
            matching: find.textContaining(label),
          ),
        );
        for (final file in project.atlas.allFiles) {
          final name = file['name'] as String;
          expect(
            find.text(name),
            names.contains(name) ? findsOneWidget : findsNothing,
            reason: label,
          );
        }
      }
    },
  );

  testWidgets('File type and size work together and count attachment records', (
    t,
  ) async {
    final project = _sample(journalOnly: true)
      ..attach('A.PDF', [1, 2, 3])
      ..attach('B.pdf', List.filled(1536, 0))
      ..attach('C.TIFF', [1])
      ..attach('D.markdown', [1])
      ..attach('E.zip', [1]);
    await _open(t, project);
    expect(find.textContaining('Celkem 6'), findsOneWidget);
    expect(find.textContaining('Prameny 5'), findsOneWidget);
    expect(find.textContaining('Deník 1'), findsOneWidget);
    expect(find.textContaining('1,5 KiB'), findsOneWidget);
    await _tap(t, find.byTooltip('Typ souboru'));
    await _tap(t, find.text('PDF'));
    expect(find.textContaining('2 / 6'), findsOneWidget);
    final first = find.text('A.PDF'), second = find.text('B.pdf');
    expect(t.getTopLeft(first).dy, lessThan(t.getTopLeft(second).dy));
    await _tap(t, find.byTooltip('Řazení'));
    await _tap(t, find.text('Největší první'));
    expect(t.getTopLeft(second).dy, lessThan(t.getTopLeft(first).dy));
    await _tap(t, find.byTooltip('Typ souboru'));
    await _tap(t, find.text('Texty'));
    expect(first, findsNothing);
    expect(find.text('List A.txt'), findsOneWidget);
    expect(find.text('D.markdown'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'absent');
    await t.pumpAndSettle();
    expect(find.textContaining('0 / 6'), findsOneWidget);
    await _tap(t, find.byTooltip('Vymazat hledání'));
    expect(find.textContaining('2 / 6'), findsOneWidget);
    await _tap(t, find.byTooltip('Typ souboru'));
    await _tap(t, find.text('Obrázky'));
    expect(find.text('C.TIFF'), findsOneWidget);
    expect(find.textContaining('1 / 6'), findsOneWidget);
    await _tap(t, find.byTooltip('Typ souboru'));
    await _tap(t, find.text('Ostatní'));
    expect(find.text('E.zip'), findsOneWidget);
  });

  testWidgets(
    'A large project stays searchable across external updates without edits',
    (t) async {
      final project = _sample(journalOnly: true);
      for (var i = 0; i < 1500; i++) {
        project.attach('Scan-$i.jpg', [i ~/ 256, i % 256]);
      }
      final vault = await _open(t, project);
      expect(find.textContaining('Celkem 1501'), findsOneWidget);
      expect(find.byType(ListTile).evaluate().length, lessThan(50));
      await t.enterText(find.byType(TextField), 'scan-1499');
      await t.pumpAndSettle();
      expect(find.text('Scan-1499.jpg'), findsOneWidget);
      final other = Vault.existing(vault.root, readSettings: false);
      try {
        final atlas = other.open(vault.current!, remember: false);
        expect(atlas.revision, 0);
        final file = atlas.media.removeLast();
        atlas.journal.add({
          'id': 'second',
          'files': [file],
        });
        other.save(atlas);
        await t.pump(const Duration(seconds: 3));
        await t.pumpAndSettle();
        expect(find.text('Scan-1499.jpg'), findsOneWidget);
        expect(find.textContaining('Zápis bez názvu'), findsOneWidget);
        expect(find.textContaining('1 / 1501'), findsOneWidget);
        expect(other.reloadIfChanged(atlas.revision), isNull);
      } finally {
        other.close();
      }
    },
  );

  testWidgets(
    'Journal-only project remains searchable above a phone keyboard',
    (t) async {
      await _open(t, _sample(journalOnly: true), phone: true);
      expect(find.text('List A.txt'), findsOneWidget);
      expect(find.byTooltip('Save a copy'), findsOneWidget);
      expect(find.byTooltip('Location'), findsOneWidget);
      final search = find.byType(TextField);
      await t.enterText(search, 'patrani');
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      expect(find.text('List A.txt').hitTestable(), findsOneWidget);
      t.view.physicalSize = const Size(780, 360);
      t.view.viewInsets = const FakeViewPadding(bottom: 190);
      await t.pumpAndSettle();
      expect(search.hitTestable(), findsOneWidget);
      expect(find.text('List A.txt').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
