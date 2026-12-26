import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String ged(String body) => '0 HEAD\n1 GEDC\n2 VERS 7.0\n$body\n0 TRLR\n';

class _Picker extends FilePicker {
  PlatformFile file(String name, String content) {
    final bytes = utf8.encode(content);
    return PlatformFile(name: name, size: bytes.length, bytes: bytes);
  }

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
  }) async => FilePickerResult(
    allowMultiple
        ? [file('scan.txt', 'original'), file('SCAN.TXT', 'unrelated')]
        : [
            file(
              'import.ged',
              ged('0 @M@ OBJE\n1 FILE media/scan.txt\n2 FORM text/plain'),
            ),
          ],
  );
}

void main() {
  test('Strom empty fields should not assert death', () {
    final result = readExchange(
      utf8.encode(
        jsonEncode({
          'version': 11,
          'persons': {
            'A': {'firstName': 'Eva', 'deathDate': '', 'deathPlace': ''},
          },
          'partnerships': {},
        }),
      ),
      'test.json',
    );
    final person = result.atlas.people.values.single;
    expect(result.warnings, isEmpty);
    expect(person.isDeceased, isFalse);
    expect(person.years, '… – …');
  });
  test('GEDZIP should reject corrupted data with invalid CRC', () {
    const scan = 'scan:1948';
    final data = ZipEncoder().encodeBytes(
      Archive()
        ..addFile(
          ArchiveFile.string(
            'gedcom.ged',
            ged('0 @M@ OBJE\n1 FILE scan.txt\n2 FORM text/plain'),
          ),
        )
        ..addFile(
          ArchiveFile.noCompress('scan.txt', scan.length, utf8.encode(scan)),
        ),
    );
    final start = latin1.decode(data).indexOf(scan);
    expect(start, greaterThan(0));
    data[start + scan.length - 1] = '9'.codeUnitAt(0);
    expect(
      () => ZipDecoder()
          .decodeBytes(data, verify: true)
          .findFile('scan.txt')!
          .content,
      throwsA(anything),
    );
    expect(() => readExchange(data, 'test.gdz'), throwsA(anything));
  });
  test(
    'GEDZIP distinct objects with the same file should retain both titles',
    () {
      final data = ZipEncoder().encodeBytes(
        Archive()
          ..addFile(
            ArchiveFile.string(
              'gedcom.ged',
              ged('''
0 @A@ INDI
1 OBJE @M1@
0 @B@ INDI
1 OBJE @M2@
0 @M1@ OBJE
1 FILE scan.txt
2 FORM text/plain
2 TITL First
0 @M2@ OBJE
1 FILE scan.txt
2 FORM text/plain
2 TITL Second'''),
            ),
          )
          ..addFile(ArchiveFile.string('scan.txt', 'witnesses')),
      );
      final result = readExchange(data, 'test.gdz');
      expect(result.warnings, isEmpty);
      String label(String personId) => result.atlas.media.singleWhere(
        (item) => item['id'] == result.atlas.people[personId]!.media.single,
      )['name'];
      expect(label('A'), 'First.txt');
      expect(label('B'), 'Second.txt');
    },
  );
  for (final reference in [
    'FAMC @F@\n2 PEDI ADOPTED',
    'FAMS @G@',
    'OBJE @M@',
  ]) {
    test(
      'GEDCOM should warn about missing ${reference.split(" ").first} target',
      () {
        final result = readExchange(
          utf8.encode(ged('0 @A@ INDI\n1 $reference')),
          'test.ged',
        );
        expect(result.warnings, isNotEmpty);
      },
    );
  }
  test('Independent citations with identical content should stay independent after GEDZIP roundtrip', () {
    final a = Atlas('Test')..sources.add({'id': 's', 'title': 'Book'});
    for (final id in ['a', 'b']) {
      a.citations.add({
        'id': id,
        'source': 's',
        'page': '42',
        'note': '',
        'text': '',
        'url': '',
      });
      a.people[id] = Person(
        id,
        id,
        'Test',
        events: [
          event('BIRT', '1900')..['citations'] = [id],
        ],
      );
    }
    a.validate();
    final result = readExchange(
      writeGed(a, bundle: true, bytes: (_) => Uint8List(0)),
      'test.gdz',
    );
    expect(result.warnings, isEmpty);
    expect(result.atlas.citations.length, 2);
    expect(
      result.atlas.people.values
          .map((p) => strings(p.events.single['citations']).single)
          .toSet()
          .length,
      2,
    );
  });
  testWidgets(
    'GEDCOM import should prefer an exact filename over a case-insensitive collision or reject the ambiguity',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('atlas-test-sidecars-');
      final vault = Vault(dir);
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });
      FilePicker.platform = _Picker();
      vault.create(Transfer(Atlas('Test'), 'test'));
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.tap(find.text(text).first);
        await tester.pumpAndSettle();
      }

      await tap('Projekty');
      await tap('Importovat GEDCOM nebo GEDZIP');
      await tap('Vybrat odpovídající soubory');
      if (find.text('Vytvořit nový projekt').evaluate().isEmpty) {
        expect(vault.projects().length, 1);
        return;
      }
      await tap('Vytvořit nový projekt');
      await tap('OK');
      final imported = vault.open(vault.current!);
      expect(imported.title, 'import');
      if (imported.media.isNotEmpty) {
        expect(
          utf8.decode(vault.bytes(imported.media.single['hash'])),
          'original',
        );
      }
    },
  );
}
