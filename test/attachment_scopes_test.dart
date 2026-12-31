import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/attachment_viewer.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _DraftPicker extends FilePicker {
  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    final bytes = Uint8List.fromList(utf8.encode('# Nově nahraný přepis'));
    return FilePickerResult([
      PlatformFile(name: 'Rozepsáno.MD', size: bytes.length, bytes: bytes),
    ]);
  }
}

Finder _inViewer(Finder finder) =>
    find.descendant(of: find.byType(AttachmentViewer), matching: finder);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(finder.first);
    await tester.pumpAndSettle();
  }
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

void _expectPage(String filename, String position) {
  expect(_inViewer(find.text(filename)), findsOneWidget);
  expect(_inViewer(find.text(position)), findsOneWidget);
}

void main() {
  late Directory dir;
  late Vault vault;
  late Transfer transfer;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-attachment-scopes-');
    vault = Vault(dir)..setPref('locale', 'cs');
    transfer = Transfer(Atlas('Ukázka'), 'test');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<String> open(WidgetTester tester) async {
    final id = vault.create(transfer);
    tester.view.physicalSize = const Size(1250, 950);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    return id;
  }

  testWidgets('A person profile shows the original plain text inline', (
    tester,
  ) async {
    const text = 'Křest dítěte\n**Příjmení matky** je nečitelné.';
    final notes = transfer.attach('Poznámky.txt', utf8.encode(text));
    transfer.atlas.people['a'] = Person('a', 'Anna', 'Bílá')..media.add(notes);
    await open(tester);
    tester.widget<TreeView>(find.byType(TreeView)).onPerson('a');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Poznámky.txt'));
    expect(
      _inViewer(find.textContaining(text, findRichText: true)),
      findsWidgets,
    );
  });

  testWidgets('All files previews a single filtered TXT from the journal', (
    tester,
  ) async {
    const text = 'Pátrání po místě narození pokračuje.';
    transfer.attach('Jiný soubor.txt', utf8.encode('Jiný obsah'));
    final draft = Transfer(Atlas(''), 'draft')
      ..attach('Přepis.TXT', utf8.encode(text));
    transfer.blobs.addAll(draft.blobs);
    transfer.atlas.journal.add({
      'id': 'log',
      'title': 'Matrika',
      'files': draft.atlas.media,
    });
    await open(tester);
    await _tap(tester, find.text('Všechny soubory'));
    await tester.enterText(find.byType(TextField), 'prepis');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Přepis.TXT'));
    expect(
      _inViewer(find.textContaining(text, findRichText: true)),
      findsWidgets,
    );
    expect(_inViewer(find.byTooltip('Další příloha')), findsNothing);
  });

  testWidgets(
    'Tree viewer removes only the displayed attachment at the chosen scope',
    (tester) async {
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      );
      final notes = transfer.attach('Poznámky.txt', [1]);
      final shared = transfer.attach('Společná.png', png);
      final copy = transfer.attach('Kopie.png', png);
      final atlas = transfer.atlas;
      atlas.people['a'] = Person('a', 'Anna', 'Bílá')
        ..media.addAll([notes, shared, copy]);
      atlas.people['b'] = Person('b', 'Eva', 'Nová')
        ..media.addAll([shared, copy]);
      atlas.sources.add({
        'id': 'book',
        'title': 'Matrika',
        'media': [shared, copy],
      });
      final id = await open(tester);
      tester.widget<TreeView>(find.byType(TreeView)).onPerson('a');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Poznámky.txt'));
      await _tap(tester, _inViewer(find.byTooltip('Další příloha')));
      final trash = _inViewer(find.byTooltip('Smazat přílohu'));
      final everywhere = find.text('Smazat z celého projektu');
      await _tap(tester, trash);
      await _tap(tester, everywhere);
      expect(
        find.textContaining('Počet osob: 2 · Prameny a citace: 1'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Zrušit'));
      _expectPage('Společná.png', '2 / 3');
      expect(vault.open(id).people['a']!.media, [notes, shared, copy]);

      await _tap(tester, trash);
      await _tap(tester, find.text('Odebrat'));
      _expectPage('Kopie.png', '2 / 2');
      final unlinked = vault.open(id);
      expect(unlinked.people['a']!.media, [notes, copy]);
      expect(unlinked.people['b']!.media, [shared, copy]);
      expect(unlinked.sources.single['media'], [shared, copy]);

      await _tap(tester, trash);
      await _tap(tester, everywhere);
      await _tap(tester, find.text('Smazat'));
      expect(_inViewer(find.text('Poznámky.txt')), findsOneWidget);
      final deleted = vault.open(id);
      expect(deleted.people['a']!.media, [notes]);
      expect(deleted.people['b']!.media, [shared]);
      expect(deleted.sources.single['media'], [shared]);
      expect(deleted.media.map((m) => m['id']), [notes, shared]);
      expect(vault.bytes(deleted.media.last['hash']), png);

      await _tap(tester, trash);
      await _tap(tester, find.text('Odebrat'));
      expect(find.byType(AttachmentViewer), findsNothing);
      expect(find.text('Poznámky.txt'), findsNothing);
      expect(vault.open(id).people['a']!.media, isEmpty);
    },
  );

  testWidgets(
    'A concurrent edit prevents deletion and keeps the preview open',
    (tester) async {
      vault.setPref('locale', 'en');
      final file = transfer.attach('Scan.txt', [1]);
      transfer.atlas.people['a'] = Person('a', 'Anna', 'Bílá')..media.add(file);
      final id = await open(tester);
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();
      tester.widget<TreeView>(find.byType(TreeView)).onPerson('a');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Scan.txt'),
        350,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey<String>('person-profile')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Scan.txt'));
      await _tap(tester, _inViewer(find.byTooltip('Delete attachment')));
      await _tap(tester, find.text('Delete from entire project'));
      final other = Vault(dir);
      try {
        other.save(other.open(id)..title = 'Newer project');
      } finally {
        other.close();
      }
      await _tap(tester, find.text('Delete'));
      expect(find.textContaining('The project changed.'), findsOneWidget);
      await _tap(tester, find.text('Cancel'));
      expect(_inViewer(find.text('Scan.txt')), findsOneWidget);
      final saved = vault.open(id);
      expect(saved.title, 'Newer project');
      expect(saved.people['a']!.media, [file]);
      expect(saved.media.single['id'], file);
    },
  );

  testWidgets('A source and its citations share one ordered gallery', (
    tester,
  ) async {
    final first = transfer.attach('List 1.txt', [1]);
    final second = transfer.attach('List 2.txt', [2]);
    final other = transfer.attach('Jiná kniha.txt', [3]);
    transfer.atlas.sources.addAll([
      {
        'id': 'book',
        'title': 'Matrika',
        'media': [first],
      },
      {
        'id': 'other',
        'title': 'Kronika',
        'media': [other],
      },
    ]);
    transfer.atlas.citations.add({
      'id': 'ref',
      'source': 'book',
      'page': '12',
      'media': [first, second],
    });
    await open(tester);
    await _tap(tester, find.text('Prameny'));
    await _tap(tester, find.text('Matrika'));
    await _tap(tester, find.text('List 2.txt'));
    _expectPage('List 2.txt', '2 / 2');
    expect(_inViewer(find.byTooltip('Smazat přílohu')), findsNothing);
    await _tap(tester, _inViewer(find.byTooltip('Předchozí příloha')));
    _expectPage('List 1.txt', '1 / 2');
    await _tap(tester, _inViewer(find.byTooltip('Zavřít')));
    await _tap(tester, find.text('List 1.txt').first);
    await _tap(tester, _inViewer(find.byTooltip('Další příloha')));
    _expectPage('List 2.txt', '2 / 2');
  });

  testWidgets(
    'Files gallery follows the visible search and assignment filter',
    (tester) async {
      final first = transfer.attach('List A.txt', [1]);
      transfer.attach('List bez pramene.txt', [2]);
      final other = transfer.attach('Mapa.txt', [3]);
      final last = transfer.attach('List B.txt', [4]);
      transfer.atlas.sources.add({
        'id': 'book',
        'title': 'Matrika',
        'media': [first, other, last],
      });
      await open(tester);
      await _tap(tester, find.text('Prameny'));
      await _tap(tester, find.text('Soubory'));
      await _tap(tester, find.text('U pramenů'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Soubor, popis, osoba nebo pramen'),
        'list',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('List A.txt'));
      _expectPage('List A.txt', '2 / 2');
      expect(_inViewer(find.byTooltip('Smazat přílohu')), findsNothing);
      await _tap(tester, _inViewer(find.byTooltip('Předchozí příloha')));
      _expectPage('List B.txt', '1 / 2');
    },
  );

  testWidgets(
    'Journal gallery isolates entries and previews saved and unsaved Markdown',
    (tester) async {
      final private = Transfer(Atlas(''), 'draft')
        ..attach('Přepis.md', utf8.encode('# Uložený přepis'))
        ..attach('Stránka.txt', [1])
        ..attach('Jiný zápis.md', utf8.encode('Vedlejší pátrání'));
      transfer.blobs.addAll(private.blobs);
      final records = private.atlas.media;
      transfer.atlas.journal.addAll([
        {'id': 'a', 'title': 'Pátrání', 'files': records.take(2).toList()},
        {
          'id': 'b',
          'title': 'Další otázka',
          'files': [records.last],
        },
      ]);
      transfer.attach('Veřejný přepis.md', utf8.encode('# Uložený přepis'));
      final id = await open(tester);
      await _tap(tester, find.text('Badatelský deník'));
      await _tap(tester, find.text('Pátrání'));
      await _tap(tester, find.text('Stránka.txt'));
      _expectPage('Stránka.txt', '2 / 2');
      await _tap(tester, _inViewer(find.byTooltip('Předchozí příloha')));
      _expectPage('Přepis.md', '1 / 2');
      expect(
        _inViewer(find.textContaining('Uložený přepis', findRichText: true)),
        findsWidgets,
      );
      await _tap(tester, _inViewer(find.byTooltip('Zavřít')));

      FilePicker.platform = _DraftPicker();
      await _tap(tester, find.text('Upravit zápis'));
      await _tap(tester, find.text('Nahrát soubor'));
      await _tap(tester, find.text('Rozepsáno.MD'));
      _expectPage('Rozepsáno.MD', '3 / 3');
      expect(_inViewer(find.byTooltip('Smazat přílohu')), findsNothing);
      expect(
        _inViewer(
          find.textContaining('Nově nahraný přepis', findRichText: true),
        ),
        findsWidgets,
      );
      await _tap(tester, _inViewer(find.byTooltip('Předchozí příloha')));
      await _tap(tester, _inViewer(find.byTooltip('Předchozí příloha')));
      _expectPage('Přepis.md', '1 / 3');
      expect(
        _inViewer(find.textContaining('Uložený přepis', findRichText: true)),
        findsWidgets,
      );
      await _tap(tester, _inViewer(find.byTooltip('Zavřít')));
      await _tap(tester, find.text('Zrušit'));
      final saved = vault.open(id);
      expect(saved.journal.first['files'], records.take(2).toList());
      expect(saved.media.single['name'], 'Veřejný přepis.md');
      await _tap(tester, find.text('Další otázka'));
      await _tap(tester, find.text('Jiný zápis.md'));
      expect(
        _inViewer(find.textContaining('Vedlejší pátrání', findRichText: true)),
        findsWidgets,
      );
      expect(_inViewer(find.byTooltip('Další příloha')), findsNothing);
    },
  );
}
