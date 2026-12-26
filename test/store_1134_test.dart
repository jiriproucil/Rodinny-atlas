import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

void main() {
  late Directory root;
  late Vault vault;
  setUp(() {
    root = Directory.systemTemp.createTempSync('atlas-1134-store-');
    vault = Vault(root);
  });
  tearDown(() {
    vault.close();
    root.deleteSync(recursive: true);
  });

  test(
    'Creation stores only referenced files, including private journal files',
    () {
      final transfer = Transfer(Atlas('Test'), 'test')
        ..attach('removed.txt', [1])
        ..attach('journal.txt', [2])
        ..attach('catalogue.txt', [2]);
      final a = transfer.atlas;
      a.deleteMedia(a.media.first['id']);
      final journalFile = a.media.removeAt(0);
      a.journal.add({
        'id': 'log',
        'files': [journalFile],
      });
      final id = vault.create(transfer);
      vault.open(id);
      expect(vault.active!.select('SELECT hash FROM media'), hasLength(1));
      final restored = vault.inspectBackup(vault.backup());
      expect(restored.atlas.allFiles, hasLength(2));
      expect(restored.blobs.values.single, [2]);
      expect(transfer.blobs, hasLength(2));
    },
  );

  test('A snapshot with an invalid revision cannot replace a good backup', () {
    final id = vault.create(Transfer(Atlas('Current'), 'test'));
    vault.open(id);
    final good = vault.backup();
    vault.active!.execute('UPDATE project SET revision=-1');
    expect(vault.backup, throwsFormatException);
    expect(root.listSync().where((f) => f.path.endsWith('.snapshot')), isEmpty);
    expect(vault.inspectBackup(good).atlas.title, 'Current');
  });

  test('Even a checksummed backup must have a valid project row', () {
    final id = vault.create(Transfer(Atlas('Current'), 'test'));
    vault.open(id);
    vault.active!.execute('UPDATE project SET revision=-1');
    final db = File('${root.path}/$id.atlasdb').readAsBytesSync();
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('project.sqlite', db))
      ..addFile(
        ArchiveFile.string(
          'manifest.json',
          jsonEncode({
            'format': 'family-atlas',
            'version': 1,
            'sha256': sha256.convert(db).toString(),
          }),
        ),
      );
    final backup = ZipEncoder().encodeBytes(archive);
    expect(() => vault.inspectBackup(backup), throwsFormatException);
    expect(root.listSync().where((f) => f.path.endsWith('.inspect')), isEmpty);
  });

  test('Revision overflow leaves the project readable and recoverable', () {
    final id = vault.create(Transfer(Atlas('Original'), 'test'));
    vault.open(id);
    const maxRevision = 0x7fffffffffffffff;
    vault.active!.execute('UPDATE project SET revision=?', [maxRevision]);
    final draft = vault.open(id)..title = 'Changed';
    expect(() => vault.save(draft), throwsStateError);
    expect(draft.revision, maxRevision);
    expect(vault.open(id).title, 'Original');
    final copy = vault.create(vault.inspectBackup(vault.backup()));
    final fresh = vault.open(copy);
    expect(fresh.revision, 0);
    vault.save(fresh..title = 'Restored');
    expect(vault.open(copy).title, 'Restored');
  });
}
