import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/agent_commands.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

import 'backup_fixtures.dart';

void main() {
  late Directory root;
  late Vault vault;
  late String project;
  setUp(() {
    root = Directory.systemTemp.createTempSync('atlas-1131-');
    vault = Vault(root);
    project = vault.create(Transfer(Atlas('Current'), 'test'));
    vault.open(project);
  });
  tearDown(() {
    vault.close();
    root.deleteSync(recursive: true);
  });

  test(
    'Invalid preference values and a late settings lock do not block projects',
    () {
      final settings = sqlite3.open('${root.path}/settings.db');
      try {
        settings.execute('INSERT INTO settings(k,v) VALUES(?,?)', [
          'theme',
          Uint8List(3),
        ]);
        expect(vault.pref('theme'), isNull);
        expect(vault.temporarySettings, isTrue);
        vault.close();
        settings.execute("DELETE FROM settings WHERE k='theme'");
        vault = Vault(root);
        expect(vault.temporarySettings, isFalse);
        settings.execute('BEGIN EXCLUSIVE');
        expect(vault.open(project).title, 'Current');
        expect(vault.temporarySettings, isTrue);
        expect(vault.pref('last'), project);
        settings.execute('ROLLBACK');
      } finally {
        settings.close();
      }
    },
  );

  test(
    'Do not replace preferences or transaction files of another project folder',
    () async {
      final other = Vault(Directory('${root.path}/legacy'));
      final id = other.create(Transfer(Atlas('Old'), 'test'));
      other.setPref('last', id);
      other.close();
      final settings = File('${other.root.path}/settings.db');
      final original = settings.readAsBytesSync();
      for (final name in [
        'settings.db',
        'settings.db-wal',
        '.atlas-write.lock',
        '$id.atlasdb-journal',
        if (Platform.isWindows) '$id.atlasdb.',
      ]) {
        await expectLater(
          vault.writeExport(File('${other.root.path}/$name'), Uint8List(4)),
          throwsFormatException,
          reason: name,
        );
      }
      expect(settings.readAsBytesSync(), original);
      final copy = File('${other.root.path}/backup.atlas');
      await vault.writeExport(copy, vault.backup());
      expect(
        vault.inspectBackup(copy.readAsBytesSync()).atlas.title,
        'Current',
      );
    },
  );

  test(
    'Malformed backup headers fail without data or scratch files left behind',
    () {
      final backup = vault.backup();
      final archive = ZipDecoder().decodeBytes(backup);
      final db = archive.findFile('project.sqlite')!.content;
      final manifest = jsonDecode(
        utf8.decode(archive.findFile('manifest.json')!.content),
      );
      final before = root.listSync().map((e) => e.path).toSet();
      for (final value in [
        null,
        'x',
        [],
        {...manifest, 'version': 1.0},
      ]) {
        final broken = ZipEncoder().encodeBytes(
          Archive()
            ..addFile(ArchiveFile.bytes('project.sqlite', db))
            ..addFile(ArchiveFile.string('manifest.json', jsonEncode(value))),
        );
        expect(() => vault.inspectBackup(broken), throwsFormatException);
      }
      expect(
        () => vault.inspectBackup(backup.sublist(0, backup.length - 22)),
        throwsFormatException,
      );
      expect(root.listSync().map((e) => e.path).toSet(), before);
      expect(vault.inspectBackup(backup).atlas.title, 'Current');
    },
  );

  test(
    'A damaged ZIP checksum cannot pass even with an intact inner database',
    () {
      final backup = vault.backup();
      final data = ByteData.sublistView(backup);
      final central = data.getUint32(backup.length - 6, Endian.little);
      expect(data.getUint32(central, Endian.little), 0x02014b50);
      backup[central + 16] ^= 1;
      expect(() => vault.inspectBackup(backup), throwsFormatException);
    },
  );

  testWidgets(
    'Unreadable preferences cannot hide healthy projects or prevent a save',
    (t) async {
      vault.close();
      final file = File('${root.path}/settings.db')
        ..writeAsStringSync('damaged');
      vault = Vault(root);
      expect(vault.temporarySettings, isTrue);
      vault.setPref('locale', 'cs');
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      expect(find.textContaining('Nastavení nelze načíst'), findsOneWidget);
      expect(vault.current, project);
      vault.save(vault.open(project)..title = 'Changed');
      expect(vault.open(project).title, 'Changed');
      final query = Vault.existing(root);
      try {
        final list = runAgentQuery(query, {'command': 'projects'});
        expect(list['projects'].single['id'], project);
      } finally {
        query.close();
      }
      expect(file.readAsStringSync(), 'damaged');
    },
  );

  testWidgets(
    'A lock on the last project does not permanently switch the startup project',
    (t) async {
      final second = vault.create(Transfer(Atlas('Fallback'), 'test'));
      final writer = Vault.existing(root);
      writer.open(project, remember: false);
      writer.active!.execute('BEGIN EXCLUSIVE');
      try {
        await t.pumpWidget(AtlasApp(vault));
        await t.pumpAndSettle();
        expect(vault.current, second);
        expect(vault.pref('last'), project);
        expect(
          find.textContaining('Poslední projekt se nepodařilo otevřít'),
          findsOneWidget,
        );
      } finally {
        writer.active!.execute('ROLLBACK');
        writer.close();
      }
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      expect(vault.current, project);
    },
  );

  test('Invalid negative revision is never opened as a writable project', () {
    vault.active!.execute('UPDATE project SET revision=-1');
    expect(vault.listProjects().single.issue, ProjectIssue.damaged);
    expect(() => vault.open(project), throwsFormatException);
  });
}
