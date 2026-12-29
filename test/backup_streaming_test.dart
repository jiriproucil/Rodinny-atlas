import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:family_atlas/backup_zip.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late Vault vault;
  late File input;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-large-');
    vault = Vault(dir);
    input = File('${dir.path}/old.atlas');
  });

  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  void noScratchFiles() {
    expect(dir.listSync().whereType<Directory>(), isEmpty);
  }

  Uint8List legacyBackup(Uint8List snapshot) {
    // Match the in-memory encoder used by 1.13.7.
    return ZipEncoder().encodeBytes(
      Archive()
        ..addFile(ArchiveFile.bytes('project.sqlite', snapshot))
        ..addFile(
          ArchiveFile.string(
            'manifest.json',
            jsonEncode({
              'format': 'family-atlas',
              'version': 1,
              'sha256': sha256.convert(snapshot).toString(),
            }),
          ),
        ),
    );
  }

  test('Foreground and worker vaults both default to 10 GiB', () {
    final reader = Vault.existing(dir, readSettings: false);
    expect(vault.maxBackupDatabaseBytes, 10737418240);
    expect(reader.maxBackupDatabaseBytes, 10737418240);
    reader.close();
  });

  test('ZIP64 uses matching disk numbers and preserves all offsets', () {
    // Only the ZIP64 locator and legacy end record need to be on disk.
    final tail = ByteData(42)
      ..setUint32(0, ZipDirectory.zip64EocdLocatorSignature, Endian.little)
      ..setUint64(8, 0x100000123, Endian.little)
      ..setUint32(16, 1, Endian.little)
      ..setUint32(20, ZipDirectory.eocdSignature, Endian.little);
    final bytes = tail.buffer.asUint8List()..fillRange(26, 40, 0xff);
    input.writeAsBytesSync(bytes);
    finishSingleVolumeZip64(input);
    finishSingleVolumeZip64(input);
    expect(input.readAsBytesSync(), bytes..fillRange(26, 28, 0));
    input.writeAsBytesSync(bytes..[16] = 2);
    expect(() => finishSingleVolumeZip64(input), throwsFormatException);
    expect(input.readAsBytesSync(), bytes);
  });

  test('Restoring an old deflated backup stages only referenced data and commits once', () async {
    final data = Transfer(Atlas('Old project'), 'test');
    final bytes = Uint8List(2 * 256 * 1024 + 17)..last = 123;
    data.attach('scan.bin', bytes);
    data.attach('same.bin', bytes);
    data.attach('empty.bin', []);
    final original = vault.create(data);
    vault.save(vault.open(original));
    vault.active!.execute("INSERT INTO media VALUES('unused', zeroblob(4))");
    vault.active!.execute('CREATE TABLE unrelated(note TEXT)');
    final snapshot = File('${dir.path}/$original.atlasdb').readAsBytesSync();
    final archive = legacyBackup(snapshot);
    expect(archive.length, lessThan(snapshot.length));
    input.writeAsBytesSync(archive);
    final prepared = await vault.prepareRestore(input);
    try {
      expect(prepared.preview.blobs, isEmpty);
      expect(prepared.preview.atlas.allFiles, hasLength(3));
      expect(vault.listProjects(), hasLength(1));
      expect(vault.current, original);
      // Confirmation is independent of changes to the picked file.
      input.writeAsStringSync('replaced');
      final id = prepared.commit();
      expect(id, isNot(original));
      expect(prepared.commit, throwsA(isA<StaleProjectEdit>()));
      expect(vault.open(id).revision, 0);
      expect(vault.active!.select('SELECT hash FROM media'), hasLength(2));
      expect(
        vault.active!.select(
          "SELECT name FROM sqlite_schema WHERE name='unrelated'",
        ),
        isEmpty,
      );
      expect(vault.bytes(sha256.convert(bytes).toString()), bytes);
      expect(vault.bytes(sha256.convert([]).toString()), isEmpty);
      expect(vault.open(original).revision, 1);
    } finally {
      prepared.dispose();
    }
    noScratchFiles();
  });

  test('Cancelling a preview cleans up and keeps the original and the selected file', () async {
    final id = vault.create(Transfer(Atlas('Current'), 'test'));
    final atlas = vault.open(id);
    final archive = await vault.backupInBackground(atlas.revision);
    try {
      await vault.writeBackup(input, archive);
    } finally {
      vault.discardBackup(archive);
    }
    final before = input.readAsBytesSync();
    final prepared = await vault.prepareRestore(input);
    prepared.dispose();
    expect(vault.projects().keys, [id]);
    expect(vault.current, id);
    expect(input.readAsBytesSync(), before);
    noScratchFiles();
  });

  test(
    'A valid archive digest cannot hide corrupt media in the last block',
    () async {
      final data = Transfer(Atlas('Broken'), 'test');
      final bytes = Uint8List(256 * 1024 + 1);
      data.attach('broken.bin', bytes);
      final id = vault.create(data);
      vault.open(id);
      bytes.last = 17;
      vault.active!.execute('UPDATE media SET data=?', [bytes]);
      final snapshot = File('${dir.path}/$id.atlasdb').readAsBytesSync();
      input.writeAsBytesSync(legacyBackup(snapshot));
      await expectLater(
        vault.prepareRestore(input),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('broken.bin'),
          ),
        ),
      );
      expect(vault.projects().keys, [id]);
      noScratchFiles();
    },
  );

  test('Reject an understated uncompressed size before importing or publishing a project', () async {
    final id = vault.create(Transfer(Atlas('Understated'), 'test'));
    final file = File('${dir.path}/$id.atlasdb');
    final archive = legacyBackup(file.readAsBytesSync());
    final fields = ByteData.sublistView(archive);
    final central = fields.getUint32(archive.length - 6, Endian.little);
    fields.setUint32(central + 24, 1, Endian.little);
    input.writeAsBytesSync(archive);
    await expectLater(vault.prepareRestore(input), throwsFormatException);
    expect(vault.projects().keys, [id]);
    noScratchFiles();
  });

  test(
    'A checksummed backup with a lost catalogue cannot discard attachments',
    () async {
      final data = Transfer(Atlas('Sample'), 'fixture')
        ..attach('scan.txt', [1, 2, 3]);
      final id = vault.create(data);
      vault.open(id);
      final body = data.atlas.toJson()..remove('media');
      vault.active!.execute('UPDATE project SET body=?', [jsonEncode(body)]);
      final snapshot = File('${dir.path}/$id.atlasdb').readAsBytesSync();
      input.writeAsBytesSync(legacyBackup(snapshot));
      await expectLater(vault.prepareRestore(input), throwsFormatException);
      expect(vault.listProjects(), hasLength(1));
      expect(vault.bytes(data.blobs.keys.single), [1, 2, 3]);
      noScratchFiles();
    },
  );
}
