import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

class _Picker extends FilePicker {
  String name = 'Matrika.pdf';
  List<int> content = [1, 2, 3];

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([
    PlatformFile(
      name: name,
      size: content.length,
      bytes: Uint8List.fromList(content),
    ),
  ]);
}

void main() {
  late Directory dir;
  late Vault vault;
  late Transfer project;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-library-');
    vault = Vault(dir);
    project = Transfer(
      Atlas('Test')
        ..people['a'] = Person('a', 'Anna', 'Bílá', maiden: 'Malá')
        ..people['b'] = Person('b', 'Jiří', 'Černý')
        ..people['c'] = Person('c', 'Eva', 'Nová'),
      'test',
    );
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  test(
    'Shared and unassigned files survive .atlas and GEDZIP, including captions',
    () {
      final a = project.atlas;
      final id = project.attach('scan.pdf', [1, 2]);
      a.media.single['caption'] = 'Rodný zápis';
      project.attach('scan.pdf', [3, 4]);
      a.media.last['caption'] = 'Zatím neznámý';
      a.setMediaPeople(id, {'a', 'b'});
      a.setMediaPeople(id, {'a', 'b'});
      expect(() => a.setMediaPeople(id, {'missing'}), throwsFormatException);
      vault.open(vault.create(project));
      final restored = vault.inspectBackup(vault.backup());
      expect(restored.atlas.toJson(), a.toJson());
      final copy = vault.open(vault.create(restored));
      final back = readExchange(
        writeGed(copy, v7: true, bundle: true, bytes: vault.bytes),
        'test.gdz',
      );
      expect(back.warnings, isEmpty);
      expect(back.atlas.media.map((f) => f['caption']), [
        'Rodný zápis',
        'Zatím neznámý',
      ]);
      final shared = back.atlas.media.first['id'];
      expect(back.atlas.people.values.map((p) => p.media), [
        [shared],
        [shared],
        <String>[],
      ]);
      expect(back.blobs.length, 2);
    },
  );

  testWidgets(
    'Catalogue search and assignment filters find the relevant evidence',
    (tester) async {
      tester.view.physicalSize = const Size(1250, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final scan = project.attach('oddací-list.pdf', [1]);
      final portrait = project.attach('Anna.jpg', [2]);
      project.attach('Kopie.jpg', [3]);
      final a = project.atlas;
      a.setMediaPeople(portrait, {'a'});
      a.sources.addAll([
        {
          'id': 'w',
          'title': 'Matrika oddaných',
          'archive': 'Praha',
          'ref': 'M 23',
        },
        {'id': 'c', 'title': 'Kronika'},
      ]);
      a.citations.add({
        'id': 'ref',
        'source': 'w',
        'text': 'Ženich ze Lhoty',
        'media': [scan],
      });
      vault.create(project);
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.tap(find.text(text).hitTestable().first);
        await tester.pumpAndSettle();
      }

      await tap('Prameny');
      final search = find.widgetWithText(TextFormField, 'Hledat v katalogu');
      for (final term in ['praha', 'M 23', 'zenich', 'oddaci-list']) {
        await tester.enterText(search, term);
        await tester.pumpAndSettle();
        expect(find.text('Matrika oddaných'), findsOneWidget);
        expect(find.text('Kronika'), findsNothing);
      }
      await tap('Soubory');
      await tap('U pramenů');
      expect(find.text('oddací-list.pdf'), findsOneWidget);
      expect(find.text('Anna.jpg'), findsNothing);
      await tap('U osob');
      expect(find.text('Anna.jpg'), findsOneWidget);
      expect(find.text('oddací-list.pdf'), findsNothing);
      await tap('Nepřiřazené');
      expect(find.text('Kopie.jpg'), findsOneWidget);
      expect(find.text('Anna.jpg'), findsNothing);
    },
  );

  test(
    'Explicit deletion cleans all links, respecting legacy shared bytes',
    () {
      final a = project.atlas;
      final id = project.attach('one.pdf', [9]);
      final other = project.attach('other.pdf', [9]);
      a.sources.add({'id': 'book', 'title': 'Test'});
      a.citations.add({
        'id': 'ref',
        'source': 'book',
        'media': [id, other],
      });
      a.setMediaPeople(id, {'a', 'b'});
      final copy = vault.open(vault.create(project));
      copy.deleteMedia(id);
      vault.save(copy);
      expect(copy.people.values.every((p) => p.media.isEmpty), isTrue);
      expect(copy.citations.single['media'], [other]);
      expect(vault.bytes(copy.media.single['hash']), [9]);
      copy.deleteMedia(other);
      vault.save(copy);
      expect(vault.inspectBackup(vault.backup()).blobs, isEmpty);
    },
  );

  for (final en in [false, true]) {
    testWidgets(
      'Add, find, reassign and delete a file (${en ? "compact EN" : "desktop CS"})',
      (tester) async {
        tester.view.physicalSize = Size(en ? 360 : 1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final picker = _Picker();
        FilePicker.platform = picker;
        vault.setPref('locale', en ? 'en' : 'cs');
        final pid = vault.create(project);
        await tester.pumpWidget(AtlasApp(vault));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          await tester.tap(finder.hitTestable().first);
          await tester.pumpAndSettle();
        }

        Future<void> save() => tap(find.text(en ? 'Save' : 'Uložit'));
        Future<void> add() =>
            tap(en ? find.byTooltip('Add file') : find.text('Přidat soubor'));
        if (en) await tap(find.byTooltip('Menu'));
        await tap(find.text(en ? 'Sources' : 'Prameny'));
        await tap(find.text(en ? 'Files' : 'Soubory'));
        await add();
        await tap(find.text(en ? 'Cancel' : 'Zrušit'));
        expect(vault.open(pid).media, isEmpty);
        await add();
        final fields = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(fields.first, 'Křest');
        await tester.enterText(fields.last, 'mala');
        await tester.pumpAndSettle();
        await tap(find.text('Anna Bílá'));
        await tester.enterText(fields.last, 'jiri');
        await tester.pumpAndSettle();
        await tap(find.text('Jiří Černý'));
        await tap(find.text(en ? 'Selected (2)' : 'Vybrané (2)'));
        expect(find.byType(CheckboxListTile), findsNWidgets(2));
        await save();
        final a = vault.open(pid);
        final mid = a.media.single['id'];
        expect(a.people['a']!.media, [mid]);
        expect(a.people['b']!.media, [mid]);
        expect(a.media.single['caption'], 'Křest');
        await tester.enterText(find.byType(TextField).first, 'krest');
        await tester.pumpAndSettle();
        expect(find.text('Matrika.pdf'), findsOneWidget);
        picker.name = 'renamed.pdf';
        await add();
        expect(
          find.textContaining(en ? 'already in the project' : 'už v projektu'),
          findsOneWidget,
        );
        await tap(find.text('Anna Bílá'));
        await save();
        expect(vault.open(pid).people['a']!.media, isEmpty);
        expect(vault.open(pid).people['b']!.media, [mid]);
        expect(vault.open(pid).media.length, 1);
        await tap(find.byTooltip(en ? 'File options' : 'Možnosti souboru'));
        await tap(find.text(en ? 'Delete from project' : 'Smazat z projektu'));
        await tap(find.text(en ? 'Delete' : 'Smazat'));
        expect(vault.open(pid).media, isEmpty);
        expect(vault.open(pid).people['b']!.media, isEmpty);
      },
    );
  }

  testWidgets('A tree profile can upload, reuse and remove only its own link', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1050);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FilePicker.platform = _Picker();
    final mid = project.attach('Archiv.pdf', [7]);
    project.atlas.setMediaPeople(mid, {'b'});
    project.atlas.sources.add({
      'id': 'book',
      'title': 'Matrika',
      'media': [mid],
    });
    final journalFile = {
      ...project.atlas.media.single,
      'id': 'private',
      'name': 'Stopa.pdf',
    };
    project.atlas.journal.add({
      'id': 'log',
      'title': 'Prověřit',
      'files': [journalFile],
    });
    final pid = vault.create(project);
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Anna Bílá'));
    await tap(find.byTooltip('Karta osoby').first);
    await tap(find.text('Vybrat z Pramenů'));
    expect(find.textContaining('Stopa.pdf'), findsNothing);
    await tap(find.textContaining('Archiv.pdf'));
    final recipient = find.widgetWithText(CheckboxListTile, 'Anna Bílá');
    expect(tester.widget<CheckboxListTile>(recipient).value, true);
    expect(tester.widget<CheckboxListTile>(recipient).onChanged, isNull);
    await tap(find.text('Uložit'));
    expect(vault.open(pid).people['a']!.media, [mid]);
    expect(vault.open(pid).people['b']!.media, [mid]);
    expect(find.text('Archiv.pdf'), findsOneWidget);
    await tap(find.text('Nahrát soubor'));
    await tap(find.widgetWithText(CheckboxListTile, 'Eva Nová'));
    await tap(find.text('Uložit'));
    final data = vault.open(pid);
    expect(data.media.length, 2);
    expect(data.people['a']!.media, [mid, data.media.last['id']]);
    expect(data.people['c']!.media, [data.media.last['id']]);
    final remove = find.descendant(
      of: find.widgetWithText(ListTile, 'Archiv.pdf'),
      matching: find.byTooltip('Odebrat z karty osoby'),
    );
    await tap(remove);
    expect(find.textContaining('Anna Bílá'), findsWidgets);
    await tap(find.text('Zrušit'));
    expect(vault.open(pid).people['a']!.media, contains(mid));
    await tap(remove);
    await tap(find.text('Odebrat'));
    expect(find.text('Archiv.pdf'), findsNothing);
    final saved = vault.open(pid);
    expect(saved.media.length, 2);
    expect(saved.people['a']!.media, [data.media.last['id']]);
    expect(saved.people['b']!.media, [mid]);
    expect(saved.sources.single['media'], [mid]);
    expect(saved.journal.single['files'], [journalFile]);
    expect(vault.bytes(journalFile['hash']), [7]);
  });

  test(
    'Private journal files survive backup only, even when source bytes match',
    () {
      final a = project.atlas;
      final id = project.attach('public.png', [9]);
      a.setMediaPeople(id, {'a', 'b'});
      expect(a.toJson()['version'], 1);
      a.sources.add({
        'id': 'book',
        'title': 'Births',
        'archive': 'Archive',
        'ref': 'N I',
        'media': [id],
      });
      final private = Transfer(Atlas(''), 'draft')
        ..attach('private.png', [9])
        ..attach('hidden.pdf', [7, 8]);
      project.blobs.addAll(private.blobs);
      a.journal.add({
        'id': 'entry',
        'person': 'a',
        'title': 'Search',
        'remarks': 'Private notes',
        'files': private.atlas.media,
      });
      expect(a.toJson()['version'], 2);
      final first = vault.open(vault.create(project));
      final restored = vault.inspectBackup(vault.backup());
      expect(restored.blobs.length, 2);
      expect(restored.atlas.toJson(), first.toJson());
      final copy = vault.open(vault.create(restored));
      final card = agentCard(copy, 'demo', 'a');
      expect(card['sources'].single['media'], [id]);
      expect(card.containsKey('journal'), isFalse);
      final back = readExchange(
        writeGed(copy, bundle: true, bytes: vault.bytes),
        'book.gdz',
      );
      expect(back.warnings, isEmpty);
      expect(back.atlas.journal, isEmpty);
      expect(back.blobs.values.single, [9]);
      expect(back.atlas.media.single['name'], 'public.png');
      expect(back.atlas.sources.single['media'], [
        back.atlas.media.single['id'],
      ]);
      expect(back.atlas.sources.single['ref'], 'N I');
      expect(
        back.atlas.people.values.where((p) => p.media.isNotEmpty).length,
        2,
      );
      copy.deleteMedia(id);
      vault.save(copy);
      expect(copy.sources.single['media'], isEmpty);
      expect(vault.bytes(private.atlas.media.first['hash']), [9]);
      copy.journal.clear();
      vault.save(copy);
      expect(vault.inspectBackup(vault.backup()).blobs, isEmpty);
    },
  );

  for (final compact in [false, true]) {
    testWidgets(
      'Source form and separate journal attachments (compact=$compact)',
      (tester) async {
        tester.view.physicalSize = Size(
          compact ? 360 : 1200,
          compact ? 740 : 920,
        );
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final picker = _Picker();
        FilePicker.platform = picker;
        final pid = vault.create(project);
        await tester.pumpWidget(AtlasApp(vault));
        await tester.pumpAndSettle();
        Future<void> tap(Finder finder) async {
          if (finder.hitTestable().evaluate().isEmpty) {
            await tester.ensureVisible(finder.first);
            await tester.pumpAndSettle();
          }
          await tester.tap(finder.hitTestable().first);
          await tester.pumpAndSettle();
        }

        Future<void> nav(String text) async {
          if (compact) await tap(find.byTooltip('Nabídka'));
          await tap(find.text(text));
        }

        Future<void> fill(String label, String value) async {
          final field = find.widgetWithText(TextFormField, label);
          await tester.ensureVisible(field);
          await tester.enterText(field, value);
          await tester.pumpAndSettle();
        }

        await nav('Prameny');
        await tap(
          compact
              ? find.byTooltip('Přidat pramen')
              : find.text('Přidat pramen'),
        );
        await fill('Název', 'Kniha svateb');
        await fill('Archiv', 'Praha');
        await tap(find.text('Nahrát soubor'));
        await tap(find.widgetWithText(CheckboxListTile, 'Anna Bílá'));
        await tap(find.widgetWithText(CheckboxListTile, 'Jiří Černý'));
        await tap(find.text('Použít'));
        expect(vault.open(pid).media, isEmpty);
        await tap(find.text('Uložit'));
        final a = vault.open(pid);
        final id = a.media.single['id'];
        expect(a.sources.single['media'], [id]);
        expect(a.people['a']!.media, [id]);
        expect(a.people['b']!.media, [id]);
        await tap(find.text('Kniha svateb'));
        expect(find.text('Matrika.pdf'), findsOneWidget);
        await tap(find.text('Upravit pramen'));
        await tap(find.byTooltip('Odebrat soubor').last);
        await tap(find.text('Zrušit'));
        expect(vault.open(pid).sources.single['media'], [id]);
        await nav('Badatelský deník');
        expect(find.text('Matrika.pdf'), findsNothing);
        await tap(
          compact ? find.byTooltip('Nový zápis') : find.text('Nový zápis'),
        );
        await fill('Název nebo otázka', 'Svatba');
        await fill('Matrika, roky, strany a výsledek', 'Rok 1910');
        await fill('Poznámky', 'Prověřit svědky');
        picker.name = 'Deník.pdf';
        await tap(find.text('Nahrát soubor'));
        expect(find.byType(CheckboxListTile), findsNothing);
        expect(find.text('Vybrat uložený'), findsNothing);
        await tap(find.text('Uložit'));
        final b = vault.open(pid);
        expect(b.journal.single['remarks'], 'Prověřit svědky');
        expect(b.journal.single['note'], 'Rok 1910');
        expect(b.journal.single['files'].single['name'], 'Deník.pdf');
        expect(b.media.single['name'], 'Matrika.pdf');
        expect(b.people['a']!.media, [id]);
        expect(b.people['c']!.media, isEmpty);
        await tap(find.text('Svatba'));
        expect(find.text('Deník.pdf'), findsOneWidget);
        await nav('Prameny');
        await tap(find.text('Soubory'));
        expect(find.text('Deník.pdf'), findsNothing);
        expect(find.text('Matrika.pdf'), findsOneWidget);
      },
    );
  }

  testWidgets(
    'Reuse a file from 1.8 and cancel edits without changing any card',
    (tester) async {
      tester.view.physicalSize = const Size(1250, 940);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final a = project.atlas;
      final id = project.attach('Původní.jpg', [11]);
      a.setMediaPeople(id, {'a'});
      a.sources.add({
        'id': 'old',
        'title': 'Matrika',
        'archive': 'Praha',
        'ref': 'M 123',
      });
      expect(a.toJson()['version'], 1);
      final pid = vault.create(project);
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f.first);
        await tester.pumpAndSettle();
        await tester.tap(f.hitTestable().first);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Prameny'));
      await tap(find.text('Matrika'));
      for (final cancel in [true, false]) {
        await tap(find.text('Upravit pramen'));
        await tap(find.text('Vybrat uložený'));
        await tap(find.textContaining('Původní.jpg'));
        await tap(find.widgetWithText(CheckboxListTile, 'Eva Nová'));
        await tap(find.text('Použít'));
        await tap(find.text(cancel ? 'Zrušit' : 'Uložit'));
        final saved = vault.open(pid);
        expect(saved.media.length, 1);
        expect(saved.sources.single['ref'], 'M 123');
        expect(strings(saved.sources.single['media']), cancel ? [] : [id]);
        expect(saved.people['c']!.media, cancel ? [] : [id]);
        expect(saved.people['a']!.media, [id]);
      }
    },
  );
}
