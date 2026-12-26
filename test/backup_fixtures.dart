import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/store.dart';

// The corruption and migration tests need small, mutable byte fixtures.
// Keep those adapters out of the app and exercise the real file-based paths.
extension BackupFixtures on Vault {
  Uint8List backup() {
    final file = backupFileSync();
    try {
      return file.readAsBytesSync();
    } finally {
      discardBackup(file);
    }
  }

  Transfer inspectBackup(List<int> bytes) {
    final dir = root.createTempSync('fixture-');
    try {
      final input = File('${dir.path}/input.atlas')..writeAsBytesSync(bytes);
      final reader = Vault.existing(
        dir,
        maxBackupDatabaseBytes: maxBackupDatabaseBytes,
      );
      try {
        final prepared = reader.prepareRestoreSync(input);
        try {
          final result = prepared.preview;
          final atlas = reader.open(prepared.commit(), remember: false);
          for (final item in atlas.allFiles) {
            final hash = item['hash'] as String;
            result.blobs[hash] = reader.bytes(hash);
          }
          return result;
        } finally {
          prepared.dispose();
        }
      } finally {
        reader.close();
      }
    } finally {
      dir.deleteSync(recursive: true);
    }
  }
}
