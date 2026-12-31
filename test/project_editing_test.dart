import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'backup_fixtures.dart';

Uint8List ged(String body) =>
    utf8.encode('0 HEAD\n1 GEDC\n2 VERS 7.0\n$body\n0 TRLR\n');

Atlas testFamily() {
  final a = Atlas('Test');
  for (final name in ['Alena', 'Boris', 'Cyril', 'Dana']) {
    a.people[name] = Person(name, name, '');
  }
  return a;
}

void main() {
  late Vault vault;
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-regression-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  test('Existing database and backup migrate old family shapes without altering the input', () {
    final a = testFamily(), id = vault.create(Transfer(a, 'test'));
    vault.open(id);
    final legacy = a.toJson()
      ..['families'] = [
        Family(
          '',
          ['Alena', 'Boris', 'Cyril'],
          children: {'Dana': 'adopted'},
          date: '1980',
        ).toJson(),
      ];
    final original = jsonEncode(legacy);
    vault.active!.execute('UPDATE project SET body=?', [original]);
    final snapshot = vault.backup();
    final converted = vault.open(id);
    expect(
      vault.active!.select('SELECT body FROM project').single['body'],
      original,
    );
    expect(
      converted.families.every((f) => f.id.isNotEmpty && f.parents.length <= 2),
      isTrue,
    );
    expect(
      converted.families
          .where((f) => f.children['Dana'] == 'adopted')
          .expand((f) => f.parents)
          .toSet(),
      {'Alena', 'Boris', 'Cyril'},
    );
    expect(converted.families.every((f) => f.date.isEmpty), isTrue);
    expect(converted.journal.single['title'], contains('1980'));
    final restored = vault.inspectBackup(snapshot);
    expect(restored.atlas.toJson(), converted.toJson());
    vault.save(converted);
    expect(vault.open(id).toJson(), converted.toJson());
    expect(vault.open(vault.create(restored)).toJson(), converted.toJson());
  });

  test(
    'Mixed parentage and the original marriage stay with the right people',
    () {
      final a = testFamily();
      final family = Family('single', ['Alena'], children: {'Dana': 'birth'});
      a.families.add(family);
      a.completeParentsForChild(family, 'Boris', 'Dana', kind: 'adopted');
      final id = vault.create(Transfer(a, 'test'));
      final opened = vault.open(id);
      expect(opened.familyWithParents({'Alena'})!.children['Dana'], 'birth');
      expect(opened.familyWithParents({'Boris'})!.children['Dana'], 'adopted');
      final pair = opened.familyWithParents({'Alena', 'Boris'})!
        ..date = '1970'
        ..datePhrase = 'na podzim'
        ..children['Cyril'] = 'birth';
      opened.removePerson('Boris');
      expect(pair.dateLabel, isEmpty);
      // Dana is Alena's daughter. This pair cannot become partners.
      expect(() => opened.completeParentsForChild(pair, 'Dana', 'Cyril'),
          throwsA(isA<FamilyLinkConflict>()));
      expect(opened.familyWithParents({'Alena', 'Dana'}), isNull);
      opened.people['Eva'] = Person('Eva', 'Eva', '');
      opened.completeParentsForChild(pair, 'Eva', 'Cyril');
      expect(opened.familyWithParents({'Alena', 'Eva'})!.dateLabel, isEmpty);
    },
  );

  test('Adding a second parent honours a later union of the same couple', () {
    final a = testFamily();
    final solo = Family('solo', ['Alena'], children: {'Dana': 'birth'});
    final first = Family('first', ['Boris', 'Alena'], date: '1980');
    final later = Family('later', ['Alena', 'Boris'], date: '1990');
    a.families.addAll([solo, first, later]);
    a.completeParentsForChild(
      solo,
      'Boris',
      'Dana',
      kind: 'birth',
      unionId: later.id,
    );
    final opened = vault.open(vault.create(Transfer(a, 'test')));
    expect(
      opened.families.firstWhere((f) => f.id == first.id).children,
      isEmpty,
    );
    expect(opened.families.firstWhere((f) => f.id == later.id).children, {
      'Dana': 'birth',
    });
  });

  test('Exact dates, ranges, phrases, name suffixes and multiline values survive interchange', () {
    final a = readExchange(
      ged(
        '0 @I@ INDI\n1 NAME Jan /Novák/ ml.\n1 OCCU @@office\n2 CONT archivist\n2 DATE BET 1880 AND 1885\n1 BIRT\n2 DATE 12 MAY 1940\n3 PHRASE na svatodušní neděli\n0 @F@ FAM\n1 HUSB @I@\n1 MARR\n2 DATE FROM 1950 TO 1952\n3 PHRASE po válce',
      ),
      'in.ged',
    ).atlas;
    for (final version7 in [true, false]) {
      final output = writeGed(a, v7: version7, bytes: (_) => Uint8List(0));
      final text = utf8.decode(output);
      expect(text, contains('1 NAME Jan /Novák/ ml.'));
      expect(text, contains('2 DATE BET 1880 AND 1885'));
      expect(text, contains('2 DATE FROM 1950 TO 1952'));
      final back = readExchange(output, 'out.ged');
      expect(back.warnings, isEmpty);
      final p = back.atlas.people.values.single;
      expect(p.events.first['value'], '@office\narchivist');
      expect(p.birth!['date'], '12 MAY 1940');
      expect(p.birth!['datePhrase'], 'na svatodušní neděli');
      expect(back.atlas.families.single.datePhrase, 'po válce');
    }
  });

  test('GEDCOM versions preserve literal at signs, legacy calendars and event flags', () {
    const body =
        '0 @A@ INDI\n1 NAME Eva\n1 NOTE a@@b\n2 CONT @@c@@d\n2 CONC @@e\n1 DEAT Y\n2 DATE @#DJULIAN@ 1 MAY 1900';
    final input = utf8.encode('0 HEAD\n1 GEDC\n2 VERS 5.5.1\n$body\n0 TRLR');
    final atlas = readExchange(input, 'input.ged').atlas;
    final person = atlas.people.values.single;
    expect(person.note, 'a@b\n@c@d@e');
    expect(person.events.single['occurred'], true);
    for (final v7 in [false, true]) {
      final output = writeGed(atlas, v7: v7, bytes: (_) => Uint8List(0));
      final encoded = utf8.decode(output);
      expect(
        encoded,
        contains(
          v7 ? '1 NOTE a@b\n2 CONT @@c@d@e' : '1 NOTE a@@b\n2 CONT @@c@@d@@e',
        ),
      );
      expect(encoded, contains('1 DEAT Y'));
      if (!v7) expect(encoded, contains('2 DATE @#DJULIAN@ 1 MAY 1900'));
      expect(
        readExchange(output, 'out.ged').atlas.people.values.single.note,
        person.note,
      );
    }
  });

  test('Standalone source citations preserve catalogue details and media in GEDZIP', () {
    final a = demonstration(false);
    final transfer = Transfer(a, 'test');
    final photo = transfer.attach('snímek.png', [1, 2, 3]);
    a.citations.add({
      ...a.citations.first,
      'id': 'unused',
      'page': '42',
      'text': 'Nový přepis',
      'media': [photo],
    });
    final output = writeGed(a, bundle: true, bytes: (h) => transfer.blobs[h]!);
    final back = readExchange(output, 'out.gdz');
    expect(back.warnings, isEmpty);
    expect(back.atlas.citations, hasLength(2));
    final c = back.atlas.citations.singleWhere((c) => c['page'] == '42');
    expect(c['text'], 'Nový přepis');
    expect(c['media'], [back.atlas.media.single['id']]);
    expect(back.blobs.values.single, [1, 2, 3]);
  });

  test(
    'Invalid ancestry is reported and an extensionless PDF receives its suffix',
    () {
      final body = ged(
        '0 @I1@ INDI\n1 OBJE @M@\n0 @I2@ INDI\n0 @F1@ FAM\n1 HUSB @I1@\n1 CHIL @I2@\n0 @F2@ FAM\n1 HUSB @I2@\n1 CHIL @I1@\n0 @M@ OBJE\n1 FILE media/scan\n2 FORM application/pdf',
      );
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('gedcom.ged', body))
        ..addFile(ArchiveFile.bytes('media/scan', utf8.encode('%PDF-1.4')));
      final r = readExchange(ZipEncoder().encodeBytes(archive), 'input.gdz');
      expect(r.atlas.media.single['name'], 'scan.pdf');
      expect(r.warnings.keys.single, contains('Ancestry cycle'));
    },
  );

  test(
    'Strom uses the map key when the ID is blank and rejects duplicate IDs',
    () {
      final people = {
        'parent': {
          'id': '',
          'firstName': 'A',
          'childIds': ['child'],
        },
        'child': {'id': 'child', 'firstName': 'B'},
      };
      Transfer read() => readExchange(
        utf8.encode(
          jsonEncode({
            'version': 11,
            'name': 'Test',
            'persons': people,
            'partnerships': {},
          }),
        ),
        'tree.json',
      );
      final r = read();
      expect(r.warnings, isEmpty);
      expect(r.atlas.familyWithParents({'parent'})!.children, {
        'child': 'birth',
      });
      people['parent']!['id'] = 'child';
      expect(read, throwsFormatException);
    },
  );

  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(1400, 1150);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.last);
    await t.pumpAndSettle();
    await t.tap(f.last);
    await t.pumpAndSettle();
  }

  testWidgets('A new child belongs to the selected second marriage', (t) async {
    final a = testFamily()
      ..families.addAll([
        Family('first', ['Alena', 'Boris'], date: '1980'),
        Family('second', ['Alena', 'Boris'], date: '1990'),
      ]);
    final id = vault.create(Transfer(a, 'test'));
    await start(t);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.text('Alena'));
    await tap(t, find.byTooltip('Přidat dítě'));
    await tap(t, find.text('＋ Založit novou osobu'));
    await tap(t, find.textContaining('Alena + Boris · 1990'));
    await tap(t, find.text('biologický vztah'));
    await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'Eva');
    await tap(t, find.text('Uložit'));
    final saved = vault.open(id);
    expect(saved.families.firstWhere((f) => f.id == 'first').children, isEmpty);
    expect(saved.families.firstWhere((f) => f.id == 'second').children.keys, [
      saved.search('Eva').single,
    ]);
  });

  testWidgets(
    'A delayed translation is reviewed for its original project and saved there',
    (t) async {
      final first = vault.create(Transfer(Atlas('Rodina A'), 'test'));
      final second = vault.create(Transfer(Atlas('Rodina B'), 'test'));
      vault.open(first);
      FlutterSecureStorage.setMockInitialValues({'atlas.gemini': 'dummy'});
      await start(t);
      await tap(t, find.text('Nastavení').first);
      final response = Completer<http.Response>();
      final command = t.widget<ListTile>(
        find.widgetWithText(ListTile, 'Přeložit vybraný zápis'),
      );
      http.runWithClient(
        () => command.onTap!(),
        () => MockClient((_) => response.future),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.widgetWithText(TextFormField, 'Vybraný text zápisu'),
        'Test originálu',
      );
      await tap(t, find.text('Uložit'));
      await tap(t, find.text('Odeslat'));
      await tap(t, find.text('Projekty').first);
      await tap(t, find.text('Rodina B'));
      response.complete(
        http.Response(
          '{"candidates":[{"content":{"parts":[{"text":"translation A"}]}}]}',
          200,
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Uložit do projektu · Rodina A'),
        findsOneWidget,
      );
      await tap(t, find.text('Uložit k ověření'));
      expect(vault.current, second);
      expect(vault.pref('last'), second);
      expect(vault.open(second).journal, isEmpty);
      expect(
        vault.open(first).journal.single['note'],
        'Test originálu\n\ntranslation A',
      );
    },
  );

  test(
    'Single-parent marriage survives unrelated deletion, GEDCOM unknown child joins couple, and redundant sibling links prune',
    () {
      final imported = readExchange(
        ged(
          '0 @I1@ INDI\n1 NAME Jan /Novák/\n'
          '0 @I2@ INDI\n1 NAME Cizí /Osoba/\n'
          '0 @F1@ FAM\n1 HUSB @I1@\n1 MARR\n2 DATE 1950\n3 PHRASE po válce',
        ),
        'in.ged',
      ).atlas;
      imported.removePerson('I2');
      expect(imported.families, hasLength(1));
      expect(imported.families.single.dateLabel, '1950 · po válce');

      final gedFamily = readExchange(
        ged(
          '0 @A@ INDI\n1 NAME Alena\n'
          '0 @B@ INDI\n1 NAME Boris\n'
          '0 @D@ INDI\n1 NAME Dana\n'
          '0 @F_SOLO@ FAM\n1 WIFE @A@\n1 CHIL @D@\n'
          '0 @F_MARR@ FAM\n1 HUSB @B@\n1 WIFE @A@\n1 MARR\n2 DATE 1980',
        ),
        'couple.ged',
      ).atlas;
      final solo = gedFamily.families.firstWhere((f) => f.id == 'F_SOLO');
      gedFamily.completeParentsForChild(solo, 'B', 'D', kind: 'birth');
      gedFamily.reconcileParentLinks();
      expect(gedFamily.families, hasLength(1));
      expect(gedFamily.families.single.id, 'F_MARR');
      expect(gedFamily.families.single.children, {'D': 'birth'});

      final siblings = testFamily()
        ..families.add(
          Family('sib', [], children: {'Cyril': 'unknown', 'Dana': 'unknown'}),
        );
      siblings.connectFamily({'Alena', 'Boris'}, {'Cyril', 'Dana'}, 'birth');
      expect(TreePlan(siblings, null).familyLines, hasLength(1));
      expect(siblings.route('Cyril', 'Dana'), hasLength(3));
    },
  );

  test(
    'Partner role conflicts are rejected and GEDCOM dates, slashes, duplicate tags and anonymous sources roundtrip cleanly',
    () {
      final a = testFamily();
      final draft = PersonRelationships(a, 'Alena');
      draft.selected[RelativeRole.partner]!.add('Boris');
      draft.selected[RelativeRole.parent]!.add('Boris');
      expect(draft.buildFamilies, throwsA(isA<FamilyLinkConflict>()));

      final dated = Atlas('Dates')
        ..people['p1'] = Person(
          'p1',
          'Anna',
          'Nováková / Svobodová',
          events: [
            {
              ...event('BIRT', '12. 5. 1940'),
              'datePhrase': 'na svatodušní neděli',
            },
          ],
        );
      final encoded7 = writeGed(dated, v7: true, bytes: (_) => Uint8List(0));
      final text7 = utf8.decode(encoded7);
      expect(text7, isNot(contains('2 DATE 12. 5. 1940')));
      expect(text7, contains('3 PHRASE 12. 5. 1940 · na svatodušní neděli'));
      final round = readExchange(encoded7, 'out.ged').atlas.people.values.single;
      expect(round.given, 'Anna');
      expect(round.surname, 'Nováková ⁄ Svobodová');
      expect(round.suffix, isEmpty);

      final dups = readExchange(
        ged(
          '0 @R1@ REPO\n1 NAME Archiv A\n'
          '0 @R2@ REPO\n1 NAME Archiv B\n'
          '0 @S1@ SOUR\n1 TITL Matrika\n1 REPO @R1@\n1 REPO @R2@\n'
          '0 SOUR\n1 TITL Anonymní kniha\n1 _CITN\n2 PAGE 9\n'
          '0 @I1@ INDI\n1 NAME A\n'
          '0 @I2@ INDI\n1 NAME B\n'
          '0 @F1@ FAM\n1 HUSB @I1@\n1 WIFE @I2@\n1 MARR\n2 DATE 1920\n1 MARR\n2 DATE 1930',
        ),
        'dups.ged',
      );
      expect(dups.warnings.keys, containsAll(['/FAM/MARR', '/SOUR/REPO']));
      expect(dups.atlas.citations.single['page'], '9');
    },
  );

  testWidgets(
    'GEDCOM 5.5.1 exports personal multiline notes only and cancelling a duplicate keeps the form',
    (t) async {
      final a = Atlas('Deník')
        ..people['p1'] = Person(
          'p1',
          'František',
          'Novotný',
          events: [
            event('BIRT', '1877')..['detail'] = 'První řádek\n\nPokračování',
          ],
        )
        ..journal.add({
          'id': 'j1',
          'title': 'Překlad zápisu',
          'note': 'Latinský originál\n\nČeský překlad',
          'status': 'pending',
          'date': '2026-12-02',
          'person': '',
        });
      final pid = vault.create(Transfer(a, 'test'));
      await start(t);
      final saved = vault.open(pid);
      final ged551 = writeGed(saved, v7: false, bytes: (_) => Uint8List(0));
      expect(utf8.decode(ged551), isNot(contains('Latinský originál')));
      expect(utf8.decode(ged551), isNot(contains('2 TYPE První řádek')));
      expect(utf8.decode(ged551), contains('2 NOTE První řádek'));
      expect(
        readExchange(ged551, 'out.ged').atlas.people.values.single.birth!['detail'],
        'První řádek\n\nPokračování',
      );

      // Cancelling Possible duplicate keeps form open for editing
      await tap(t, find.text('Rodokmen').first);
      final tree = t.state<TreeViewState>(find.byType(TreeView));
      expect(tree.history, isEmpty);
      await tap(t, find.text('Celý strom'));
      expect(tree.history, isEmpty);

      await tap(t, find.text('Přidat osobu'));
      await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'František');
      await t.enterText(
        find.widgetWithText(TextFormField, 'Příjmení'),
        'Novotný',
      );
      await tap(t, find.text('Uložit'));
      expect(find.text('Možná shoda'), findsOneWidget);
      await tap(t, find.text('Zrušit'));
      expect(find.text('Nová osoba'), findsOneWidget);
      await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'Václav');
      await tap(t, find.text('Uložit'));
      expect(vault.open(pid).search('Václav Novotný'), hasLength(1));
    },
  );

  testWidgets(
    'Mobile profile sheet shows SnackBar errors on top and recovery view deletes broken projects',
    (t) async {
      // 1. Broken project deletion when vault.current == null
      final brokenId = vault.create(Transfer(Atlas('Poškozený'), 'test'));
      vault.open(brokenId);
      vault.active!.execute('UPDATE project SET body=?', ['{"version":99}']);
      vault.close();
      vault = Vault(dir)..setPref('locale', 'cs');
      await start(t);
      expect(vault.current, isNull);
      await tap(t, find.byTooltip('Smazat projekt „Poškozený“'));
      await tap(t, find.text('Smazat'));
      expect(vault.projects(), isEmpty);

      // 2. Mobile bottom sheet shows localized error visibly on top of sheet
      t.view.physicalSize = const Size(360, 760);
      vault.create(Transfer(demonstration(false), 'demo'));
      vault.close();
      vault = Vault(dir)..setPref('locale', 'cs');
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Nabídka'));
      await tap(t, find.text('Osoby'));
      await tap(t, find.text('Kateřina Bílá'));
      await tap(t, find.byTooltip('Přidat partnera'));
      await t.enterText(find.widgetWithText(TextField, 'Hledat'), 'Antonin ');
      await t.pumpAndSettle();
      await tap(t, find.textContaining('Antonín Vacek'));
      expect(
        find.textContaining('Partnerství již existuje').hitTestable(),
        findsOneWidget,
      );
    },
  );
}
