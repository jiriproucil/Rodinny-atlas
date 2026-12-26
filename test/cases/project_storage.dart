import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../backup_fixtures.dart';

void main() {
  late Directory dir;
  late Vault vault;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-store-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });
  final exe = File('release/$appVersion/Windows/agent/bin/atlas.exe');
  test('A fresh Windows GUI vault should be visible to the bundled CLI', () {
    final guiRoot = Directory('${dir.path}/jiriproucil/Family Atlas/Atlas');
    final gui = Vault(guiRoot);
    final id = gui.create(Transfer(Atlas('Synthetic'), 'test'));
    gui.close();
    final explicit = Process.runSync(
      exe.absolute.path,
      ['--root', guiRoot.path, 'projects'],
      environment: {'APPDATA': dir.path},
    );
    expect(explicit.exitCode, 0, reason: '${explicit.stderr}');
    expect(explicit.stdout, contains(id));
    final result = Process.runSync(
      exe.absolute.path,
      ['projects'],
      environment: {'APPDATA': dir.path},
    );
    expect(result.exitCode, 0, reason: '${result.stderr}');
    expect(result.stdout, contains(id));
  }, skip: !Platform.isWindows || !exe.existsSync());
  test('Backup must report a damaged media blob before announcing success', () {
    final transfer = Transfer(Atlas('Test'), 'test')..attach('a.txt', [1, 2]);
    vault.open(vault.create(transfer));
    vault.active!.execute('UPDATE media SET data=?', [
      Uint8List.fromList([1, 3]),
    ]);
    Uint8List? bytes;
    try {
      bytes = vault.backup();
    } on FormatException {
      return;
    }
    // If the writer produced a backup, it must be restorable.
    vault.inspectBackup(bytes);
  });
  test('A malformed project body must not be listed as a healthy project', () {
    final id = vault.create(Transfer(Atlas('Broken'), 'test'));
    vault.open(id);
    vault.active!.execute("UPDATE project SET body='{'");
    expect(() => vault.open(id), throwsFormatException);
    expect(vault.damagedProjectFiles(), contains(id));
  });
  test('Duplicate journal IDs must be rejected before importing a backup', () {
    final a = demonstration(false);
    vault.open(vault.create(Transfer(a, 'test')));
    a.journal.add({...a.journal.first, 'title': 'Second'});
    vault.active!.execute('UPDATE project SET body=?', [
      jsonEncode(a.toJson()),
    ]);
    expect(() => vault.inspectBackup(vault.backup()), throwsFormatException);
  });
  for (final death in [true, false]) {
    testWidgets(
      death
          ? 'Closing a research lead preserves an imported negative DEAT N'
          : 'Closing a conflicting research lead preserves the original cited birth',
      (t) async {
        t.view.physicalSize = const Size(1400, 1000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final line = death
            ? '1 DEAT N'
            : '1 BIRT\n2 DATE 1850\n2 SOUR @S1@\n3 PAGE 12';
        final transfer = readExchange(
          utf8.encode(
            '0 HEAD\n1 GEDC\n2 VERS 7.0\n0 @I1@ INDI\n1 NAME Ada /Test/\n$line\n0 @S1@ SOUR\n1 TITL Book\n0 TRLR\n',
          ),
          'test.ged',
        );
        final a = transfer.atlas;
        final p = a.people.values.single;
        a.journal.add({
          'id': 'j',
          'person': p.id,
          'title': 'Finding',
          'status': 'pending',
          'date': '2026',
          'note': 'Confirmed',
        });
        final id = vault.create(transfer);
        await t.pumpWidget(AtlasApp(vault));
        await t.pumpAndSettle();
        Future<void> tap(Finder f) async {
          await t.tap(f.hitTestable().first);
          await t.pumpAndSettle();
        }

        await tap(find.text('Badatelský deník'));
        await tap(find.text('Finding'));
        expect(find.text(p.pickerLabel), findsOneWidget);
        await tap(find.text('Upravit zápis'));
        await t.enterText(
          find.widgetWithText(TextFormField, 'Matrika, roky, strany a výsledek'),
          death ? 'Death in 1920' : 'Birth in 1860',
        );
        await tap(find.text('K ověření'));
        await tap(find.text('Ověřeno'));
        await tap(find.text('Uložit'));
        final saved = vault.open(id);
        final person = saved.people.values.single;
        expect(saved.journal.single['status'], 'verified');
        expect(saved.journal.single['person'], isEmpty);
        expect(saved.journal.single['subject'], p.pickerLabel);
        expect(person.events, p.events);
        if (death) {
          expect(person.death!['value'], 'N');
          expect(person.death!['date'], isEmpty);
          expect(person.isDeceased, isFalse);
        } else {
          expect(person.birth!['date'], '1850');
          expect(person.birth!['citations'], [saved.citations.single['id']]);
          expect(saved.citations.single['page'], '12');
        }
      },
    );
  }
}
