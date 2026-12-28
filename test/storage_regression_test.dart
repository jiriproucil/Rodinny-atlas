import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart';

class _AttachmentPicker extends FilePicker {
  late PlatformFile file;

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
  }) async => FilePickerResult([file]);
}

void main() {
  late Directory root;
  late Vault vault;

  setUp(() {
    root = Directory.systemTemp.createTempSync('atlas-storage-regression-');
    vault = Vault(root);
  });
  tearDown(() {
    vault.close();
    root.deleteSync(recursive: true);
  });

  test(
    'A full database reports the original error and keeps the project usable',
    () {
      final id = vault.create(Transfer(Atlas('Original'), 'test'));
      final draft = vault.open(id);
      final db = vault.active!;
      // Restrict only this SQLite connection, without filling the actual disk.
      final limit = db.select('PRAGMA max_page_count').single.values.first;
      db.execute('PRAGMA max_page_count=1');
      final upload = Transfer(draft, 'test')
        ..attach('large.pdf', Uint8List(128 * 1024));
      try {
        expect(
          () => vault.save(draft, upload.blobs),
          throwsA(
            isA<SqliteException>().having(
              (e) => e.resultCode,
              'SQLITE_FULL',
              13,
            ),
          ),
        );
        expect(db.autocommit, isTrue);
        expect(draft.revision, 0);
        expect(vault.mediaSizes(), isEmpty);
      } finally {
        db.execute('PRAGMA max_page_count=$limit');
      }
      final saved = vault.open(id);
      expect(saved.media, isEmpty);
      expect(saved.revision, 0);
      vault.save(draft, upload.blobs);
      expect(vault.open(id).media.single['name'], 'large.pdf');
    },
  );

  test('Export preserves settings in a second Atlas folder with no current projects', () async {
    final folder = Directory(
      path.join(root.path, 'legacy', 'Family Atlas', 'Atlas'),
    );
    final other = Vault(folder)..setPref('locale', 'en');
    other.close();
    final settings = File(path.join(folder.path, 'settings.db'));
    final original = settings.readAsBytesSync();
    for (final name in [
      'settings.db',
      'settings.db-wal',
      '.atlas-write.lock',
    ]) {
      await expectLater(
        vault.writeExport(File(path.join(folder.path, name)), Uint8List(1)),
        throwsFormatException,
      );
    }
    expect(settings.readAsBytesSync(), original);
    final copy = File(path.join(folder.path, 'copy.txt'));
    await vault.writeExport(copy, Uint8List.fromList([42]));
    expect(copy.readAsBytesSync(), [42]);
  });

  testWidgets(
    'A truncated file never reaches the gallery. Path-only picks keep the original bytes',
    (tester) async {
      final picker = _AttachmentPicker();
      FilePicker.platform = picker;
      vault.setPref('locale', 'en');
      final id = vault.create(Transfer(Atlas('Test'), 'test'));
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        await tester.tap(find.text(label).hitTestable().first);
        await tester.pumpAndSettle();
      }

      await tap('Sources');
      await tap('Files');
      picker.file = PlatformFile(
        name: 'lost.txt',
        size: 12,
        bytes: Uint8List(0),
      );
      await tap('Add file');
      expect(
        find.textContaining('Could not read the entire file.'),
        findsOneWidget,
      );
      expect(find.byType(Dialog), findsNothing);
      expect(vault.open(id).media, isEmpty);

      final original = File(path.join(root.path, 'scan.txt'))
        ..writeAsBytesSync([65, 66]);
      picker.file = PlatformFile(
        name: 'scan.txt',
        path: original.path,
        size: 2,
      );
      await tap('Add file');
      for (var i = 0; i < 80 && find.byType(Dialog).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pumpAndSettle();
      }
      await tap('Save');
      final saved = vault.open(id);
      expect(saved.media.single['name'], 'scan.txt');
      expect(vault.bytes(saved.media.single['hash']), [65, 66]);
      expect(original.readAsBytesSync(), [65, 66]);
    },
  );
}
