import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

class _PausedBackupVault extends Vault {
  _PausedBackupVault(super.root);

  final pending = Completer<File>();
  int attempts = 0;

  @override
  Future<File> backupInBackground(int revision) {
    attempts++;
    return pending.future;
  }
}

class _BackupPicker extends FilePicker {
  _BackupPicker(this.destination, {this.onPick});

  final File destination;
  final VoidCallback? onPick;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    expect(bytes, isNull);
    onPick?.call();
    return destination.path;
  }
}

void main() {
  late Directory dir;
  late Vault vault;
  late String project;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-export-safe-');
    vault = Vault(dir)..setPref('locale', 'cs');
    project = vault.create(Transfer(Atlas('Example'), 'test'));
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> openProjects(WidgetTester tester, _BackupPicker picker) async {
    FilePicker.platform = picker;
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Projekty'));
    await tester.pumpAndSettle();
  }

  Future<void> backup(WidgetTester tester, _BackupPicker picker) async {
    await openProjects(tester, picker);
    await tester.tap(find.text('Zálohovat aktuální projekt'));
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      if (find.byType(SnackBar).evaluate().isNotEmpty) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    fail('The desktop backup did not finish.');
  }

  testWidgets(
    'Backup keeps navigation responsive and stops before Save As after a project switch',
    (tester) async {
      vault.close();
      final paused = _PausedBackupVault(dir);
      vault = paused;
      final other = vault.create(Transfer(Atlas('Other'), 'test'));
      vault.open(project);
      var picked = false;
      await openProjects(
        tester,
        _BackupPicker(
          File('${dir.path}/old.atlas'),
          onPick: () => picked = true,
        ),
      );
      final start = find.text('Zálohovat aktuální projekt');
      await tester.tap(start);
      await tester.tap(start);
      await tester.pump();
      expect(paused.attempts, 1);
      final working = find.widgetWithText(ListTile, 'Vytvářím zálohu…');
      expect(tester.widget<ListTile>(working).onTap, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Other'));
      await tester.pump();
      expect(vault.current, other);
      paused.pending.complete(vault.backupFileSync());
      await tester.pumpAndSettle();
      expect(picked, isFalse);
      expect(find.textContaining('Spusťte export znovu'), findsOneWidget);
      await tester.tap(find.text('Projekty'));
      await tester.pumpAndSettle();
      expect(start, findsOneWidget);
    },
  );

  test(
    'Background backup captures the requested project and its attachments',
    () async {
      final source = Transfer(Atlas('Photos'), 'test')
        ..attach('scan.jpg', [1, 2, 3]);
      final id = vault.create(source);
      final data = vault.open(id);
      vault.save(data..title = 'Revised');
      final result = vault.backupInBackground(data.revision);
      vault.open(project);
      final staged = await result;
      final restored = vault.inspectBackup(staged.readAsBytesSync());
      vault.discardBackup(staged);
      expect(restored.atlas.title, 'Revised');
      expect(restored.blobs.values.single, [1, 2, 3]);
      expect(vault.current, project);
      expect(vault.pref('last'), project);
    },
  );

  test('Background backup rejects stale snapshots, invalid media and oversized databases', () async {
    final source = Transfer(Atlas('Checks'), 'test')
      ..attach('scan.jpg', [1, 2, 3]);
    final id = vault.create(source);
    final data = vault.open(id);
    vault.save(data);
    await expectLater(
      vault.backupInBackground(0),
      throwsA(isA<StaleProjectEdit>()),
    );
    final limited = Vault(dir, maxBackupDatabaseBytes: 1)..open(id);
    try {
      await expectLater(
        limited.backupInBackground(data.revision),
        throwsFormatException,
      );
    } finally {
      limited.close();
    }
    vault.active!.execute('DELETE FROM media');
    await expectLater(
      vault.backupInBackground(data.revision),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('scan.jpg'),
        ),
      ),
    );
    expect(dir.listSync().where((f) => f.path.endsWith('.snapshot')), isEmpty);
  });

  testWidgets(
    'A concurrent edit during Save As preserves the previous backup',
    (tester) async {
      final old = File('${dir.path}/old.atlas')..writeAsStringSync('previous');
      await backup(
        tester,
        _BackupPicker(
          old,
          onPick: () {
            final writer = Vault.existing(dir);
            try {
              writer.save(writer.open(project)..title = 'Later');
            } finally {
              writer.close();
            }
          },
        ),
      );
      expect(old.readAsBytesSync(), 'previous'.codeUnits);
      expect(find.textContaining('Spusťte export znovu'), findsOneWidget);
      expect(vault.open(project).title, 'Later');
    },
  );

  testWidgets('A backup cannot replace an unopened project in the vault', (
    tester,
  ) async {
    final other = vault.create(Transfer(Atlas('Other'), 'test'));
    vault.open(project);
    final database = File('${dir.path}/$other.atlasdb');
    final original = database.readAsBytesSync();
    await backup(tester, _BackupPicker(database));
    expect(database.readAsBytesSync(), original);
    expect(vault.open(other).title, 'Other');
    expect(find.text('Soubor uložen'), findsNothing);
  });

  test(
    'An export cannot replace a project in another Atlas installation',
    () async {
      final alternate = Vault(Directory('${dir.path}/legacy'));
      final other = alternate.create(Transfer(Atlas('Other'), 'test'));
      alternate.close();
      final file = File('${dir.path}/legacy/$other.atlasdb');
      final original = file.readAsBytesSync();
      await expectLater(
        vault.writeExport(file, Uint8List(1)),
        throwsFormatException,
      );
      expect(file.readAsBytesSync(), original);
    },
  );

  testWidgets('A completed backup can replace another backup and be restored', (
    tester,
  ) async {
    final old = File('${dir.path}/old.atlas')..writeAsStringSync('previous');
    await backup(tester, _BackupPicker(old));
    expect(vault.inspectBackup(old.readAsBytesSync()).atlas.title, 'Example');
    expect(find.text('Soubor uložen'), findsOneWidget);
  });

  test('If an edit invalidates the staged export, preserve the old file and clean up', () async {
    final original = File('${dir.path}/tree.atlas')
      ..writeAsStringSync('previous');
    vault.open(project);
    final bytes = vault.backup();
    await expectLater(
      vault.writeExport(
        original,
        bytes,
        beforeWrite: () {
          if (dir.listSync().any((e) => e.path.endsWith('.tmp'))) {
            throw StaleProjectEdit();
          }
        },
      ),
      throwsA(isA<StaleProjectEdit>()),
    );
    expect(original.readAsStringSync(), 'previous');
    expect(dir.listSync().where((e) => e.path.endsWith('.tmp')), isEmpty);
  }, skip: Platform.isMacOS);
}
