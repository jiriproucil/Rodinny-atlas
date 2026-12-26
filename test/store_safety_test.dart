import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

void main() {
  late Directory dir;
  late Vault vault;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-store-safety-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  test('Backup names the corrupt or missing journal attachment and leaves no snapshot', () {
    final transfer = Transfer(Atlas('Test'), 'test')
      ..attach('scan.pdf', [1, 2]);
    final attachment = transfer.atlas.media.removeLast();
    transfer.atlas.journal.add({
      'id': 'log',
      'title': 'Research',
      'note': '',
      'person': '',
      'date': '',
      'status': 'pending',
      'files': [attachment],
    });
    final id = vault.create(transfer);
    vault.open(id);
    final good = vault.backup();
    vault.active!.execute('UPDATE media SET data=?', [
      Uint8List.fromList([1, 3]),
    ]);
    final failed = throwsA(
      isA<FormatException>().having(
        (e) => e.message,
        'message',
        contains('scan.pdf'),
      ),
    );
    expect(vault.backup, failed);
    vault.active!.execute('DELETE FROM media');
    expect(vault.backup, failed);
    expect(dir.listSync().where((f) => f.path.endsWith('.snapshot')), isEmpty);
    expect(vault.inspectBackup(good).blobs.values.single, [1, 2]);
    expect(vault.current, id);
  });

  test('A locked database is not damaged and returns after rollback', () {
    final id = vault.create(Transfer(Atlas('Locked'), 'test'));
    vault.open(id);
    vault.active!.execute('BEGIN EXCLUSIVE');
    try {
      expect(vault.listProjects().single.issue, ProjectIssue.busy);
      expect(vault.damagedProjectFiles(), isEmpty);
    } finally {
      vault.active!.execute('ROLLBACK');
    }
    expect(vault.projects(), {id: 'Locked'});
  });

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

  testWidgets(
    'Unreadable and unsupported projects keep their titles and distinct status',
    (t) async {
      final broken = vault.create(Transfer(Atlas('Broken'), 'test'));
      vault.open(broken);
      vault.active!.execute('UPDATE project SET body=?', ['{']);
      final newer = vault.create(Transfer(Atlas('Newer'), 'test'));
      vault.open(newer);
      vault.active!.execute('UPDATE project SET body=?', ['{"version":99}']);
      final good = vault.create(Transfer(Atlas('Healthy'), 'test'));
      expect(vault.projects(), {good: 'Healthy'});
      expect(vault.damagedProjectFiles(), [broken]);
      await start(t);
      expect(vault.current, good);
      await tap(t, find.text('Projekty'));
      expect(find.text('Broken'), findsOneWidget);
      expect(find.text('Newer'), findsOneWidget);
      expect(find.text('Poškozený soubor projektu'), findsOneWidget);
      expect(
        find.textContaining('Nepodporovaná verze projektu'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Closing or reopening research updates only its entry, including legacy subjects',
    (t) async {
      final a = Atlas('Test');
      final birth = event('BIRT', '1850', 'Praha');
      final denial = event('DEAT', '')..['value'] = 'N';
      a.sources.add({'id': 's', 'title': 'Matrika'});
      a.citations.add({'id': 'c', 'source': 's', 'page': '12'});
      birth['citations'] = ['c'];
      final person = a.people['p'] = Person('p', 'Ada', 'Šedá', events: [birth, denial]);
      a.journal.add({
        'id': 'j',
        'person': 'p',
        'title': 'Nález',
        'status': 'pending',
        'date': '2026',
        'note': 'Zápis',
        'remarks': 'Poznámka',
      });
      final id = vault.create(Transfer(a, 'test'));
      await start(t);
      await tap(t, find.text('Badatelský deník'));
      final search = find.widgetWithText(TextFormField, 'Hledat v deníku');
      await t.enterText(search, 'nenalezeno');
      await t.pumpAndSettle();
      expect(find.text('Nález'), findsNothing);
      await t.enterText(search, 'seda');
      await t.pumpAndSettle();
      await tap(t, find.text('Nález'));
      expect(find.text(person.pickerLabel), findsOneWidget);
      expect(find.byTooltip('Ověřit a uložit údaj'), findsNothing);
      await tap(t, find.text('Upravit zápis'));
      await tap(t, find.text('K ověření'));
      await tap(t, find.text('Ověřeno'));
      await tap(t, find.text('Uložit'));

      final saved = vault.open(id);
      expect(saved.people['p']!.toJson(), person.toJson());
      expect(saved.citations, a.citations);
      expect(saved.journal.single['person'], isEmpty);
      expect(saved.journal.single['subject'], person.pickerLabel);
      expect(saved.journal.single['status'], 'verified');
      expect(saved.journal.single['remarks'], 'Poznámka');
      expect(find.text('Nález').hitTestable(), findsOneWidget);
      await tap(t, find.text('Rozpracované (0)'));
      expect(find.text('Nález'), findsNothing);
      await tap(t, find.text('Uzavřené (1)'));
      if (find.text('Upravit zápis').hitTestable().evaluate().isEmpty) {
        await tap(t, find.text('Nález'));
      }
      await tap(t, find.text('Upravit zápis'));
      await tap(t, find.text('Ověřeno'));
      await tap(t, find.text('K ověření'));
      await tap(t, find.text('Uložit'));
      expect(find.text('Nález').hitTestable(), findsOneWidget);
      expect(vault.open(id).journal.single['status'], 'pending');
    },
  );
}
