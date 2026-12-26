import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _ged(String body) =>
    utf8.encode('0 HEAD\n1 GEDC\n2 VERS 7.0\n$body\n0 TRLR\n');

void main() {
  test('Strom ignores blank dates and preserves place-only events', () {
    final result = readExchange(
      utf8.encode(
        jsonEncode({
          'version': 11,
          'persons': {
            'A': {'birthDate': ' ', 'birthPlace': null, 'deathPlace': '\t'},
            'B': {
              'birthDate': ' 1881 ',
              'deathDate': '',
              'deathPlace': ' Praha ',
            },
          },
          'partnerships': {},
        }),
      ),
      'people.json',
    );
    expect(result.atlas.people['A']!.events, isEmpty);
    final b = result.atlas.people['B']!;
    expect(b.birth!['date'], '1881');
    expect(b.death!['place'], 'Praha');
    expect(b.isDeceased, isTrue);
  });

  test('GEDZIP verifies the main record before accepting altered text', () {
    final ged = _ged('0 @A@ INDI\n1 NAME Zora');
    final data = ZipEncoder().encodeBytes(
      Archive()..addFile(ArchiveFile.noCompress('gedcom.ged', ged.length, ged)),
    );
    expect(readExchange(data, 'ok.gdz').atlas.people['A']!.given, 'Zora');
    final offset = latin1.decode(data).indexOf('Zora');
    expect(offset, greaterThan(0));
    data[offset] = 'D'.codeUnitAt(0);
    expect(
      () => readExchange(data, 'bad.gdz'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('gedcom.ged'),
        ),
      ),
    );
  });

  test(
    'File matches prefer exact names, keep ambiguity and support old prefixes',
    () {
      final choices = gedSidecarCandidates(
        [
          'a/scan.txt',
          'b/Scan.txt',
          'C:\\M1-Petr%20B.jpg',
          'c/photo.jpg',
          'd/unrelated.jpg',
        ],
        ['SCAN.TXT', 'scan.txt', 'Petr B.jpg', 'photo.jpg', 'photo.jpg'],
      );
      expect(choices, {
        'a/scan.txt': [1],
        'b/Scan.txt': [0, 1],
        'C:\\M1-Petr%20B.jpg': [2],
        'c/photo.jpg': [3, 4],
      });
    },
  );

  test(
    'Wrong-type references identify their targets without creating false links',
    () {
      final result = readExchange(
        _ged('''
0 @A@ INDI
1 FAMC @M@
2 PEDI ADOPTED
1 FAMS @B@
1 OBJE @F@
0 @B@ INDI
0 @M@ OBJE
1 FILE media/photo.jpg
2 FORM image/jpeg
0 @F@ FAM
1 HUSB @B@'''),
        'test.ged',
        sidecars: {
          'media/photo.jpg': Uint8List.fromList([1, 2]),
        },
      );
      expect(
        result.warnings.keys,
        containsAll([
          contains('FAMC → FAM · @M@'),
          contains('FAMS → FAM · @B@'),
          contains('OBJE → OBJE · @F@'),
        ]),
      );
      expect(result.atlas.people['A']!.media, isEmpty);
      expect(result.atlas.families.single.children, isEmpty);
      expect(result.atlas.media, hasLength(1));
    },
  );

  test(
    'Two objects can share bytes without sharing captions or assignments',
    () {
      final result = readExchange(
        _ged('''
0 @A@ INDI
1 OBJE @M@
0 @B@ INDI
1 OBJE @M@
1 OBJE @N@
0 @M@ OBJE
1 FILE photo.jpg
2 FORM image/jpeg
1 NOTE Left
0 @N@ OBJE
1 FILE photo.jpg
2 FORM image/jpeg
1 NOTE Right'''),
        'image.ged',
        sidecars: {
          'photo.jpg': Uint8List.fromList([1, 2]),
        },
      );
      expect(result.warnings, isEmpty);
      expect(result.blobs, hasLength(1));
      expect(result.atlas.media.map((m) => m['caption']), ['Left', 'Right']);
      final a = result.atlas.people['A']!, b = result.atlas.people['B']!;
      expect(b.media, hasLength(2));
      expect(b.media.first, a.media.single);
      expect(b.media.last, isNot(a.media.single));
    },
  );

  for (final format in ['5.5.1', '7', 'GEDZIP']) {
    test(
      '$format preserves explicit single-parent families after reconciliation',
      () {
        final a = Atlas('Test');
        for (final id in ['A', 'B', 'C']) {
          a.people[id] = Person(id, id, 'Test');
        }
        a.families.addAll([
          Family('couple', ['A', 'B'], date: '1990'),
          Family('first', ['A'], children: {'C': 'birth'}),
          Family(
            'second',
            ['B'],
            children: {'C': 'birth'},
            separateParentage: true,
          ),
        ]);
        final bundle = format == 'GEDZIP';
        final data = writeGed(
          a,
          bundle: bundle,
          v7: format != '5.5.1',
          bytes: (_) => throw StateError('No media'),
        );
        final result = readExchange(data, bundle ? 'test.gdz' : 'test.ged');
        expect(result.warnings, isEmpty);
        result.atlas.reconcileParentLinks();
        expect(result.atlas.families, hasLength(3));
        expect(
          result.atlas.families
              .singleWhere((f) => f.parents.length == 2)
              .children,
          isEmpty,
        );
        final single = result.atlas.families.singleWhere(
          (f) => f.separateParentage,
        );
        expect(result.atlas.people[single.parents.single]!.given, 'B');
        expect(result.atlas.people[single.children.keys.single]!.given, 'C');
      },
    );

    test('$format preserves shared, independent and standalone citations', () {
      final transfer = Transfer(Atlas('Test'), 'test');
      final a = transfer.atlas;
      final photo = transfer.attach('one.jpg', [1, 2, 3]);
      a.sources.add({
        'id': 's',
        'title': 'Register',
        'media': [photo],
      });
      for (final id in ['shared', 'independent', 'standalone']) {
        a.citations.add({
          'id': id,
          'source': 's',
          'page': '42',
          'media': [photo],
        });
      }
      for (final id in ['A', 'B', 'C']) {
        a.people[id] = Person(
          id,
          id,
          'Test',
          events: [
            event('BIRT', '1900')
              ..['citations'] = [id == 'C' ? 'independent' : 'shared'],
          ],
        );
      }
      final bundle = format == 'GEDZIP';
      final data = writeGed(
        a,
        bundle: bundle,
        v7: format != '5.5.1',
        bytes: (hash) => transfer.blobs[hash]!,
      );
      final result = readExchange(
        data,
        bundle ? 'test.gdz' : 'test.ged',
        sidecars: bundle
            ? const {}
            : {'media/one.jpg': transfer.blobs.values.single},
      );
      expect(result.warnings, isEmpty);
      expect(result.atlas.citations, hasLength(3));
      expect(result.atlas.media, hasLength(1));
      final imageId = result.atlas.media.single['id'];
      expect(result.atlas.sources.single['media'], [imageId]);
      for (final c in result.atlas.citations) {
        expect(c['media'], [imageId]);
      }
      String citation(String name) => strings(
        result.atlas.people.values
            .singleWhere((p) => p.given == name)
            .birth!['citations'],
      ).single;
      expect(citation('A'), citation('B'));
      expect(citation('A'), isNot(citation('C')));
    });
  }

  test(
    'Conflicting citation IDs do not overwrite evidence or force sharing',
    () {
      final result = readExchange(
        _ged('''
0 @S@ SOUR
1 TITL Book
0 @A@ INDI
1 BIRT
2 SOUR @S@
3 PAGE 1
3 _ATLAS_CID C1
0 @B@ INDI
1 BIRT
2 SOUR @S@
3 PAGE 2
3 _ATLAS_CID C1'''),
        'test.ged',
      );
      expect(result.atlas.citations.map((c) => c['page']), ['1', '2']);
      expect(result.warnings.keys.single, contains('C1'));
    },
  );
}
