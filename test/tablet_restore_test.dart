import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _BackupPicker extends FilePicker {
  _BackupPicker(this.file);

  final File file;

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
  }) async {
    expect(withData, isFalse);
    return FilePickerResult([
      PlatformFile(
        name: 'Rodina.atlas',
        size: file.lengthSync(),
        path: file.path,
      ),
    ]);
  }
}

void main() {
  for (final size in [const Size(820, 1180), const Size(1180, 820)]) {
    testWidgets('Restore .atlas as a new project on a tablet $size', (t) async {
      final dir = Directory.systemTemp.createTempSync('atlas-tablet-');
      final vault = Vault(dir)..setPref('locale', 'cs');
      addTearDown(() {
        t.view.reset();
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final id = vault.create(Transfer(demonstration(false), 'test'));
      final original = vault.open(id);
      final backup = vault.backupFileSync();
      FilePicker.platform = _BackupPicker(backup);
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = size * t.view.devicePixelRatio;
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();

      Future<void> tap(Finder target) async {
        await t.ensureVisible(target.first);
        await t.pumpAndSettle();
        await t.tap(target.hitTestable().first);
        await t.pumpAndSettle();
      }

      final menu = find.byTooltip('Nabídka');
      if (menu.evaluate().isNotEmpty) await tap(menu);
      await tap(find.text('Projekty'));
      await t.tap(find.text('Obnovit ze zálohy'));
      for (var i = 0; i < 100; i++) {
        await t.pump(const Duration(milliseconds: 20));
        if (find.text('Náhled přenosu').evaluate().isNotEmpty) break;
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      await t.pumpAndSettle();
      expect(backup.existsSync(), isTrue);
      vault.discardBackup(backup);
      expect(find.text('Náhled přenosu'), findsOneWidget);
      expect(vault.projects(), hasLength(1));
      await tap(find.text('Vytvořit nový projekt'));
      expect(find.text('Projekt byl přenesen'), findsOneWidget);
      await tap(find.text('OK'));
      expect(vault.projects(), hasLength(2));
      expect(vault.current, isNot(id));
      expect(vault.open(vault.current!).people.keys, original.people.keys);
      expect(t.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  }
}
