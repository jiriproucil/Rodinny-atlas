import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

void main() {
  late Directory root;
  late Vault vault;
  late Transfer transfer;
  late String id;

  setUp(() {
    root = Directory.systemTemp.createTempSync('atlas-integrity-');
    vault = Vault(root);
    transfer = Transfer(Atlas('Sample'), 'fixture')
      ..attach('scan.txt', [1, 2, 3]);
    id = vault.create(transfer);
    vault.open(id);
  });

  tearDown(() {
    vault.close();
    root.deleteSync(recursive: true);
  });

  test(
    'Missing or null collections are not treated as intentional deletions',
    () {
      final good = vault.backup();
      for (final section in const [
        'people',
        'families',
        'sources',
        'citations',
        'journal',
        'media',
      ]) {
        for (final missing in [true, false]) {
          final body = transfer.atlas.toJson();
          if (missing) {
            body.remove(section);
          } else {
            body[section] = null;
          }
          vault.active!.execute('UPDATE project SET body=?', [
            jsonEncode(body),
          ]);
          expect(
            vault.listProjects().single.issue,
            ProjectIssue.damaged,
            reason: section,
          );
          expect(() => vault.open(id), throwsFormatException);
        }
      }
      expect(vault.backup, throwsFormatException);
      expect(vault.bytes(transfer.blobs.keys.single), [1, 2, 3]);
      expect(vault.inspectBackup(good).blobs.values.single, [1, 2, 3]);
    },
  );

  test('Duplicate media rows cannot make a save erase both copies', () {
    final draft = vault.open(id)..title = 'Changed';
    // Simulate a damaged database rebuilt without its unique key.
    final db = vault.active!;
    db.execute('ALTER TABLE media RENAME TO original');
    db.execute('CREATE TABLE media AS SELECT * FROM original');
    db.execute('INSERT INTO media SELECT * FROM original');
    db.execute('DROP TABLE original');
    expect(() => vault.save(draft), throwsFormatException);
    expect(draft.revision, 0);
    expect(db.select('SELECT data FROM media'), hasLength(2));
    expect(vault.open(id).title, 'Sample');
  });
}
