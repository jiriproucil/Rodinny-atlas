import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _GedPicker extends FilePicker {
  _GedPicker({this.zipName, this.missingBytes = 0});
  final String? zipName;
  final int missingBytes;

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
    final bytes = utf8.encode('''0 HEAD
1 GEDC
2 VERS 7.0
0 @P@ INDI
1 NAME Petr
0 @Q@ INDI
1 NAME Anna
0 @C@ INDI
1 NAME Eva
0 @U@ FAM
1 HUSB @P@
1 WIFE @Q@
0 @A@ FAM
1 HUSB @P@
1 CHIL @C@
0 @B@ FAM
1 WIFE @Q@
1 CHIL @C@
0 @S@ SOUR
1 TITL Pramen
0 TRLR''');
    if (zipName != null) {
      expect(allowedExtensions, contains('zip'));
      final zip = ZipEncoder().encodeBytes(
        Archive()..addFile(ArchiveFile.bytes('gedcom.ged', bytes)),
      );
      return FilePickerResult([
        PlatformFile(name: zipName!, size: zip.length, bytes: zip),
      ]);
    }
    return FilePickerResult([
      PlatformFile(
        name: 'rodina.ged',
        size: bytes.length + missingBytes,
        bytes: bytes,
      ),
    ]);
  }
}

void main() {
  late Vault vault;
  setUp(() {
    final dir = Directory.systemTemp.createTempSync('atlas-import-');
    vault = Vault(dir);
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
  });

  Future<void> start(WidgetTester t) async {
    t.view.physicalSize = const Size(1250, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    await t.tap(find.text(label).hitTestable().first);
    await t.pumpAndSettle();
  }

  testWidgets('Transfer preview reports the family count after opening', (
    t,
  ) async {
    FilePicker.platform = _GedPicker();
    await start(t);
    await tap(t, 'Projekty');
    await tap(t, 'Importovat GEDCOM nebo GEDZIP');
    expect(find.text('Náhled přenosu'), findsOneWidget);
    expect(find.textContaining('Rodiny: 1'), findsOneWidget);
    expect(find.textContaining('Prameny: 1'), findsOneWidget);
    await tap(t, 'Vytvořit nový projekt');
    expect(vault.open(vault.current!).families.single.children.keys, ['C']);
    expect(find.textContaining('Rodiny: 1'), findsOneWidget);
  });

  testWidgets('An incomplete copy never reaches project creation', (t) async {
    FilePicker.platform = _GedPicker(missingBytes: 17);
    await start(t);
    await tap(t, 'Projekty');
    final before = vault.listProjects().length;
    await tap(t, 'Importovat GEDCOM nebo GEDZIP');
    expect(find.textContaining('Soubor nelze celý přečíst'), findsOneWidget);
    expect(find.text('Náhled přenosu'), findsNothing);
    expect(vault.listProjects(), hasLength(before));
  });

  testWidgets('An Android GEDZIP export can be imported without renaming', (
    t,
  ) async {
    FilePicker.platform = _GedPicker(zipName: 'Novotní.gdz.zip');
    await start(t);
    await tap(t, 'Projekty');
    await tap(t, 'Importovat GEDCOM nebo GEDZIP');
    expect(find.text('Náhled přenosu'), findsOneWidget);
    expect(find.textContaining('GEDZIP 7.0\nNovotní\n'), findsOneWidget);
    await tap(t, 'Vytvořit nový projekt');
    final copy = vault.open(vault.current!);
    expect(copy.title, 'Novotní');
    expect(copy.people, hasLength(3));
  });

  testWidgets('Sources without a GEDCOM title remain visible and searchable', (
    t,
  ) async {
    final input = readExchange(
      utf8.encode('''0 HEAD
1 GEDC
2 VERS 7.0
0 @S@ SOUR
1 ABBR Paměti
1 AUTH Marie Nováková
0 @B@ SOUR
1 TITL Kronika
0 TRLR'''),
      'test.ged',
    );
    vault.create(input);
    await start(t);
    await tap(t, 'Prameny');
    expect(find.text('Paměti'), findsOneWidget);
    expect(find.textContaining('Marie Nováková'), findsOneWidget);
    for (final term in ['pameti', 'novakova']) {
      await t.enterText(
        find.widgetWithText(TextFormField, 'Hledat v katalogu'),
        term,
      );
      await t.pumpAndSettle();
      expect(find.text('Paměti'), findsOneWidget);
      expect(find.text('Kronika'), findsNothing);
    }
    await tap(t, 'Paměti');
    await tap(t, 'Upravit pramen');
    await t.enterText(find.widgetWithText(TextFormField, 'Archiv'), 'Praha');
    await tap(t, 'Uložit');
    final saved = vault.open(vault.current!).sources.first;
    expect(saved['title'], '');
    expect(saved['archive'], 'Praha');
    expect(saved['author'], 'Marie Nováková');
    expect(saved['abbr'], 'Paměti');
  });
}
