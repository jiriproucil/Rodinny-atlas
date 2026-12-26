import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/project_roots.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

import '../backup_fixtures.dart';

void main() {
  late Directory dir;
  late Vault vault;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-edits-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });
  String create(String name) => vault.create(Transfer(Atlas(name), 'test'));
  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(1400, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f.hitTestable().first);
    await t.pumpAndSettle();
  }

  void externalChange(String id) {
    final other = Vault.existing(dir);
    try {
      final a = other.open(id, remember: false);
      a.title = 'New version';
      a.people['p'] = Person('p', 'Ada', 'Test');
      other.save(a);
    } finally {
      other.close();
    }
  }

  testWidgets(
    'deleting from an old confirmation must not delete a newer revision',
    (t) async {
      final active = create('Active');
      final target = create('Old title');
      vault.open(active);
      await start(t);
      await tap(t, find.text('Projekty'));
      await tap(t, find.byTooltip('Smazat projekt „Old title“'));
      expect(find.text('Smazat projekt „Old title“?'), findsOneWidget);
      externalChange(target);
      expect(vault.projects()[target], 'New version');
      await tap(t, find.text('Smazat'));
      expect(vault.projects()[target], 'New version');
    },
  );

  testWidgets(
    'the research draft is still available after a concurrent save conflict',
    (t) async {
      final id = create('Test');
      await start(t);
      await tap(t, find.text('Badatelský deník'));
      await tap(t, find.text('Nový zápis'));
      const draft = 'Unsaved transcription of the register';
      await t.enterText(
        find.widgetWithText(TextFormField, 'Název nebo otázka'),
        draft,
      );
      externalChange(id);
      await t.pump(const Duration(seconds: 3));
      await tap(t, find.text('Uložit'));
      final saved = vault.open(id);
      expect(saved.people, contains('p'));
      expect(saved.journal, isEmpty);
      expect(find.text(draft), findsOneWidget);
      expect(find.textContaining('Projekt se mezitím změnil'), findsOneWidget);
    },
  );

  testWidgets(
    'deleting the last broken project cannot expose editors without a database',
    (t) async {
      final damaged = newId();
      File(path.join(dir.path, '$damaged.atlasdb'))
          .writeAsStringSync('not SQLite');
      await start(t);
      await tap(t, find.byTooltip('Smazat projekt „$damaged“'));
      await tap(t, find.text('Smazat'));
      expect(vault.hasProjectFiles, isFalse);
      await tap(t, find.text('Badatelský deník'));
      expect(vault.current, isNull);
      expect(find.text('Nový zápis'), findsNothing);
    },
  );

  test('a detached draft cannot overwrite another active project at the same revision', () {
    final first = create('First');
    final second = vault.create(
      Transfer(Atlas('Second'), 'test')..attach('proof.txt', [1, 2]),
    );
    final draft = vault.open(first)..title = 'First changed';
    final other = vault.open(second);
    expect(other.revision, draft.revision);
    try {
      vault.save(draft);
    } on StateError {
      // Rejecting the write preserves the proper project and its attachments.
    }
    final reread = vault.open(second);
    expect(
      [
        reread.title,
        reread.media.map((m) => m['name']).toList(),
        vault.active!.select('SELECT hash FROM media').length,
      ],
      [
        'Second',
        ['proof.txt'],
        1,
      ],
    );
  });

  test('an event with an invalid date type cannot pass backup checks and crash year rendering', () {
    final id = create('Broken date');
    vault.open(id);
    final a = Atlas('Broken date');
    a.people['p'] = Person(
      'p',
      'Ada',
      'Test',
      events: [event('BIRT', '1870')..['date'] = 1870],
    );
    vault.active!.execute('UPDATE project SET body=?', [
      jsonEncode(a.toJson()),
    ]);
    try {
      final validated = vault.inspectBackup(vault.backup());
      final restored = vault.open(vault.create(validated));
      expect(() => restored.people['p']!.years, returnsNormally);
    } on FormatException {
      // A damaged record may instead be explicitly rejected during import.
    }
  });

  test(
    'an ambiguous birth and residence sharing an event ID cannot be backed up',
    () {
      final id = create('Duplicate event IDs');
      vault.open(id);
      final a = Atlas('Duplicate event IDs');
      a.people['p'] = Person(
        'p',
        'Ada',
        'Test',
        events: [
          event('RESI', '1900')..['id'] = 'same',
          event('BIRT', '1850')..['id'] = 'same',
        ],
      );
      a.journal.add({
        'id': 'j',
        'title': 'Finding',
        'note': 'Entry',
        'person': 'p',
        'date': '',
        'status': 'pending',
      });
      vault.active!.execute('UPDATE project SET body=?', [
        jsonEncode(a.toJson()),
      ]);
      expect(
        vault.backup,
        throwsA(isA<FormatException>().having(
          (e) => e.message, 'message', contains('duplicate event ID'),
        )),
      );
    },
  );

  test(
    'folder discovery ignores unrelated files with the atlasdb suffix',
    () {
      final modern = Directory(windowsProjectRoots(dir.path).single.path)
        ..createSync(recursive: true);
      final legacy = Directory(
        path.join(dir.path, 'cz.rodinnyatlas', 'Family Atlas', 'Atlas'),
      );
      final other = Vault(legacy);
      try {
        other.create(Transfer(Atlas('Real project'), 'test'));
      } finally {
        other.close();
      }
      File(path.join(modern.path, 'copy.atlasdb'))
          .writeAsStringSync('not a project filename');
      expect(windowsProjectRoots(dir.path).map((d) => d.path), [legacy.path]);
    },
  );
}
