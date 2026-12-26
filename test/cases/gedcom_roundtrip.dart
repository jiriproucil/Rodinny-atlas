import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../backup_fixtures.dart';

Uint8List _ged(String body) =>
    utf8.encode('0 HEAD\n1 GEDC\n2 VERS 7.0\n$body\n0 TRLR\n');

void main() {
  test('GEDZIP should not legitimize a damaged source attachment', () {
    final dir = Directory.systemTemp.createTempSync('atlas-gdz-check-');
    final vault = Vault(dir);
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    final t = Transfer(Atlas('Sample'), 'test')
      ..attach('scan.txt', utf8.encode('1948'));
    final atlas = vault.open(vault.create(t));
    vault.active!.execute('UPDATE media SET data=?', [utf8.encode('1949')]);
    expect(vault.backup, throwsFormatException);
    Uint8List output;
    try {
      output = writeGed(atlas, bundle: true, bytes: vault.bytes);
    } on FormatException {
      return;
    }
    final imported = readExchange(output, 'copy.gdz');
    expect(
      utf8.decode(imported.blobs.values.single),
      '1948',
      reason: 'An exported archive must not silently replace the scan and its digest.',
    );
  });

  test('Strom child with two possible unions must not be assigned by input order', () {
    String? assignedYear(List<String> dates) {
      final result = readExchange(
        utf8.encode(
          jsonEncode({
            'version': 11,
            'persons': {
              'A': {'firstName': 'Anna'},
              'B': {'firstName': 'Boris'},
              'C': {
                'firstName': 'Eva',
                'parentIds': ['A', 'B'],
              },
            },
            'partnerships': {
              for (final date in dates)
                date: {
                  'id': date,
                  'person1Id': 'A',
                  'person2Id': 'B',
                  'marriageDate': date,
                  'childIds': [],
                },
            },
          }),
        ),
        'sample.json',
      );
      if (result.warnings.isNotEmpty) return null;
      return result.atlas.families
          .where((f) => f.hasMarriage && f.children.containsKey('C'))
          .firstOrNull
          ?.date;
    }

    expect(
      [
        assignedYear(['1970', '1990']),
        assignedYear(['1990', '1970']),
      ],
      [null, null],
      reason: 'The source identified the parents, not a particular marriage.',
    );
  });

  test('GEDCOM repeated FAMC must not silently undo an adoption', () {
    final result = readExchange(
      _ged('''
0 @A@ INDI
1 FAMS @F@
0 @C@ INDI
1 FAMC @F@
2 PEDI ADOPTED
1 FAMC @F@
0 @F@ FAM
1 HUSB @A@
1 CHIL @C@'''),
      'test.ged',
    );
    if (result.warnings.isEmpty) {
      expect(result.atlas.families.single.children['C'], 'adopted');
    }
  });

  test('GEDCOM REPO must not use a person as an archive', () {
    final result = readExchange(
      _ged('''
0 @A@ INDI
1 NAME Eva /Test/
0 @S@ SOUR
1 TITL Register
1 REPO @A@
2 CALN 123'''),
      'test.ged',
    );
    expect(result.atlas.sources.single['archive'], isEmpty);
    expect(result.warnings, isNotEmpty);
  });

  test('GEDCOM missing shared note should be reported as unresolved', () {
    final result = readExchange(
      _ged('0 @A@ INDI\n1 SNOTE @MISSING@'),
      'test.ged',
    );
    expect(
      result.warnings,
      isNotEmpty,
      reason:
          'The note field now contains "${result.atlas.people['A']!.note}".',
    );
  });

  test('GEDZIP must preserve explicit sibling groups during an Atlas round trip', () {
    final a = Atlas('Test')
      ..people['A'] = Person('A', 'Anna', 'Test')
      ..people['B'] = Person('B', 'Eva', 'Test')
      ..families.add(
        Family('siblings', [], children: {'A': 'unknown', 'B': 'unknown'}),
      );
    expect(a.families.single.siblingGroup, isTrue);
    final output = writeGed(
      a,
      bundle: true,
      bytes: (_) => throw StateError('No media'),
    );
    final result = readExchange(output, 'siblings.gdz');
    final back = result.atlas;
    back.removePerson(back.people.keys.first);
    expect(
      back.families,
      isEmpty,
      reason: 'Deleting either sibling left a family with one child and no parents.',
    );
  });

  test('GEDCOM 5.5.1 must not replace a literal percent filename with another scan', () {
    final t = Transfer(Atlas('Test'), 'test')
      ..attach('scan%20A.jpg', [1, 2, 3]);
    final ged = writeGed(
      t.atlas,
      v7: false,
      bytes: (_) => throw StateError('No media'),
    );
    final missing = readExchange(ged, 'test.ged');
    final reference = missing.warnings.keys.single.substring('FILE · '.length);
    expect(reference, 'media/scan%20A.jpg');
    final candidates = gedSidecarCandidates(
      [reference],
      ['scan%20A.jpg', 'scan A.jpg'],
    );
    expect(
      candidates[reference],
      contains(0),
      reason: 'The only offered scan is a different file named with a space.',
    );
  });

  test('GEDZIP must flag duplicate entries with different bytes under the same name', () {
    final data = ZipEncoder().encodeBytes(
      Archive()
        ..addFile(
          ArchiveFile.bytes(
            'gedcom.ged',
            _ged('0 @M@ OBJE\n1 FILE scan.txt\n2 FORM text/plain'),
          ),
        )
        ..addFile(ArchiveFile.string('scan.txt', '1948'))
        ..addFile(ArchiveFile.string('copy.txt', '1949')),
    );
    // Archive.add normally replaces a duplicate, so rename the second entry
    // in both ZIP headers after encoding. Both payload CRCs remain valid.
    final matches = 'copy.txt'.allMatches(latin1.decode(data)).toList();
    expect(matches, hasLength(2));
    for (final m in matches) {
      data.setRange(m.start, m.end, ascii.encode('scan.txt'));
    }
    Transfer result;
    try {
      result = readExchange(data, 'test.gdz');
    } on FormatException {
      return;
    }
    expect(
      result.warnings,
      isNotEmpty,
      reason: 'Silently imported ${utf8.decode(result.blobs.values.single)}.',
    );
  });

  test('An event detail entered separately from its classification must stay a detail', () {
    final a = Atlas('Test')
      ..people['A'] = Person(
        'A',
        'Anna',
        'Test',
        events: [event('BIRT', '1948')..['detail'] = 'According to the census'],
      );
    final output = writeGed(
      a,
      bundle: true,
      bytes: (_) => throw StateError('No media'),
    );
    final birth = readExchange(
      output,
      'test.gdz',
    ).atlas.people.values.single.birth!;
    expect(
      birth['detail'],
      'According to the census',
      reason: 'The text became TYPE = "${birth['classification']}".',
    );
  });
}
