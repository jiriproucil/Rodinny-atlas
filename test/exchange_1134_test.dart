import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

Transfer _ged(String body, {bool legacy = false}) => readExchange(
  utf8.encode(
    '0 HEAD\n1 GEDC\n2 VERS ${legacy ? "5.5.1" : "7.0"}\n$body\n0 TRLR\n',
  ),
  'test.ged',
);

void main() {
  test('Android ZIP suffixes keep GEDZIP attachments and copy numbers', () {
    final source = Transfer(Atlas('Test'), 'test');
    final id = source.attach('scan.jpg', [10, 20, 30]);
    source.atlas.people['i'] = Person('i', 'Adam', 'Test', media: [id]);
    final bytes = writeGed(
      source.atlas,
      bundle: true,
      bytes: (hash) => source.blobs[hash]!,
    );
    for (final (name, title) in [
      ('Test.gdz.zip', 'Test'),
      ('Test.GEDZIP.ZIP', 'Test'),
      ('Test.gdz (2).zip', 'Test (2)'),
      ('Test.1.gdz', 'Test.1'),
    ]) {
      final copy = readExchange(bytes, name);
      expect(copy.atlas.title, title);
      expect(
        copy.atlas.people.values.single.media.single,
        copy.atlas.media.single['id'],
      );
      expect(copy.blobs.values.single, [10, 20, 30]);
    }
    final backup = ZipEncoder().encodeBytes(
      Archive()..addFile(ArchiveFile.string('manifest.json', '{}')),
    );
    expect(() => readExchange(backup, 'Wrong.gdz.zip'), throwsFormatException);
  });

  test('GEDZIP never substitutes the text of a symbolic link for a scan', () {
    final zip = Archive()
      ..addFile(
        ArchiveFile.string('gedcom.ged', '''0 HEAD
1 GEDC
2 VERS 7.0
0 @I@ INDI
1 OBJE @A@
1 OBJE @B@
0 @A@ OBJE
1 FILE media/portrait.jpg
0 @B@ OBJE
1 FILE media/real.jpg
0 TRLR'''),
      )
      ..addFile(ArchiveFile.symlink('media/portrait.jpg', 'real.jpg'))
      ..addFile(ArchiveFile.bytes('media/real.jpg', [1, 2, 3]));
    final copy = readExchange(ZipEncoder().encodeBytes(zip), 'test.gdz');
    expect(copy.atlas.media.single['name'], 'real.jpg');
    expect(copy.atlas.people['I']!.media, [copy.atlas.media.single['id']]);
    expect(copy.blobs.values.single, [1, 2, 3]);
    expect(copy.warnings, {'FILE · media/portrait.jpg': 1});
  });

  test(
    'Embedded attachments respect FORM and titles for generic data URIs',
    () {
      final t = _ged('''0 @M@ OBJE
1 FILE data:application/octet-stream;base64,IyBB
2 FORM text/markdown
2 TITL Přepis
1 FILE data:application/octet-stream;base64,Qg==
2 TITL Inventář.pdf
1 FILE data:image/tiff;base64,Qw==
2 TITL Kopie.tiff
1 FILE data:audio/wav;base64,RA==
2 TITL Rozhovor
1 FILE data:application/octet-stream;base64,RQ==''');
      final ged = utf8.decode(writeGed(t.atlas, bytes: (h) => t.blobs[h]!));
      expect(ged, contains('2 FORM image/tiff'));
      expect(ged, contains('2 FORM audio/wav'));
      for (final copy in [
        t,
        readExchange(
          writeGed(t.atlas, bundle: true, bytes: (h) => t.blobs[h]!),
          'test.gdz',
        ),
      ]) {
        expect(copy.atlas.media.map((m) => m['name']), [
          'Přepis.md',
          'Inventář.pdf',
          'Kopie.tiff',
          'Rozhovor.wav',
          'attachment.bin',
        ]);
        expect(copy.warnings, isEmpty);
        expect(copy.blobs.values.map(utf8.decode), ['# A', 'B', 'C', 'D', 'E']);
      }
    },
  );

  for (final bundle in [false, true]) {
    test(
      'GEDCOM 7 keeps local dates separate from wording (bundle=$bundle)',
      () {
        final a = Atlas('Test')
          ..people['p'] = Person(
            'p',
            'Anna',
            'Test',
            events: [
              event('BIRT', '12. 5. 1900')
                ..['datePhrase'] = 'v květnu · zápis z roku 1901',
              event('RESI', '1922-03-01'),
              event('EVEN', '')..['datePhrase'] = 'před válkou',
              event('OCCU', 'asi 1935')..['datePhrase'] = 'asi 1935',
            ],
          )
          ..families.add(
            Family(
              'f',
              ['p'],
              date: '13. 4. 1920',
              datePhrase: 'po Velikonocích',
            ),
          );
        final data = writeGed(
          a,
          bundle: bundle,
          bytes: (_) => throw StateError('No media'),
        );
        if (!bundle) {
          final ged = utf8.decode(data);
          expect(
            ged,
            contains(
              '2 DATE\n3 PHRASE 12. 5. 1900 · v květnu · zápis z roku 1901\n',
            ),
          );
          expect(ged, isNot(contains('2 DATE 12. 5. 1900')));
        }
        final copy = readExchange(data, bundle ? 'test.gdz' : 'test.ged');
        expect(copy.warnings, isEmpty);
        final events = copy.atlas.people.values.single.events;
        expect(events.map((e) => (e['date'], e['datePhrase'])), [
          ('12. 5. 1900', 'v květnu · zápis z roku 1901'),
          ('1922-03-01', null),
          ('', 'před válkou'),
          ('asi 1935', 'asi 1935'),
        ]);
        final family = copy.atlas.families.single;
        expect(family.date, '13. 4. 1920');
        expect(family.datePhrase, 'po Velikonocích');
      },
    );
  }

  test('An edited standard date or phrase wins over a stale extension', () {
    final copy = _ged('''0 @I@ INDI
1 BIRT
2 DATE 1899
3 PHRASE rok 1899
3 _ATLAS_DATE 15. 5. 1900
1 OCCU
2 DATE
3 PHRASE dnes již neznámé
3 _ATLAS_DATE 1903-02-01''');
    final events = copy.atlas.people.values.single.events;
    expect(events.first['date'], '1899');
    expect(events.first['datePhrase'], 'rok 1899');
    expect(events.last['date'], isEmpty);
    expect(events.last['datePhrase'], 'dnes již neznámé');
    expect(
      copy.warnings.keys.where((s) => s.endsWith('/_ATLAS_DATE')),
      hasLength(2),
    );
  });

  for (final legacy in [true, false]) {
    test(
      'An unlinked GEDCOM marriage is available for review (legacy=$legacy)',
      () {
        final copy = _ged('''0 @A@ INDI
0 @F@ FAM
1 HUSB @missing@
1 CHIL @invalid@
1 MARR
2 DATE 1900
0 @G@ FAM
1 MARR Y
0 @H@ FAM
1 CHIL @A@
1 MARR
2 DATE 1901''', legacy: legacy);
        final a = Atlas.read(copy.atlas.toJson())..reconcileParentLinks();
        expect(a.families.single.date, '1901');
        expect(a.families.single.children.keys, ['A']);
        final entries = a.journal;
        expect(entries, hasLength(2));
        expect(entries.every((e) => e['status'] == 'pending'), isTrue);
        expect(entries.first['title'], contains('1900'));
        expect(entries.first['note'], contains('missing'));
        expect(entries.first['note'], contains('invalid'));
        expect(entries.last['note'], contains('GEDCOM · G'));
        expect(
          copy.warnings.keys,
          contains(contains('Unidentified union · G')),
        );
      },
    );

    test(
      'An archive does not displace a source reference (legacy=$legacy)',
      () {
        final copy = _ged('''0 @R@ REPO
1 NAME Archiv
0 @S@ SOUR
1 TITL Matrika
1 _REF N I
1 REPO @R@
0 @T@ SOUR
1 TITL Další matrika
1 _REF N II
1 REPO @R@
2 CALN''', legacy: legacy);
        expect(copy.atlas.sources.map((s) => s['ref']), ['N I', 'N II']);
        expect(
          copy.atlas.sources.every((s) => s['archive'] == 'Archiv'),
          isTrue,
        );
        expect(copy.warnings, isEmpty);
      },
    );
  }

  test('A conflicting alternative signature is reported', () {
    final copy = _ged('''0 @R@ REPO
1 NAME Archiv
0 @S@ SOUR
1 TITL Matrika
1 _REF N II
1 REPO @R@
2 CALN N I''');
    expect(copy.atlas.sources.single['ref'], 'N I');
    expect(copy.warnings.keys, contains('/SOUR/_REF'));
  });
}
