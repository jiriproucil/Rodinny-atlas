import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _ged(String body, {bool legacy = false}) => utf8.encode(
  '0 HEAD\n1 GEDC\n2 VERS ${legacy ? "5.5.1" : "7.0"}\n$body\n0 TRLR\n',
);

Transfer _strom(Json people, [Json partnerships = const {}]) => readExchange(
  utf8.encode(
    jsonEncode({
      'version': 11,
      'persons': people,
      'partnerships': partnerships,
    }),
  ),
  'test.json',
);

void main() {
  test('An unlinked Strom marriage date remains visible for review', () {
    final transfer = _strom(
      {
        'p': {'firstName': 'Eva'},
      },
      {
        'f': {'id': 'f', 'person1Id': 'missing', 'marriageDate': '1872'},
      },
    );
    expect(transfer.atlas.families, isEmpty);
    final finding = transfer.atlas.journal.single;
    expect(finding['title'], contains('1872'));
    expect(finding['note'], contains('missing'));
    expect(finding['status'], 'pending');
    expect(transfer.warnings, isNotEmpty);
  });

  test('A hidden file cannot lend an extension to a file without one', () {
    final t = Transfer(Atlas('Test'), 'test')
      ..attach('.hidden', [1])
      ..attach('scan', [1]);
    final zip = writeGed(t.atlas, bundle: true, bytes: (h) => t.blobs[h]!);
    final copy = readExchange(zip, 'tree.gdz');
    expect(copy.atlas.media.map((m) => m['name']), ['.hidden', 'scan']);
  });
  test(
    'An encoded path never substitutes another scan with a literal percent',
    () {
      final ged = _ged('''0 @I@ INDI
1 OBJE @A@
0 @J@ INDI
1 OBJE @B@
0 @A@ OBJE
1 FILE media/scan%20A.txt
0 @B@ OBJE
1 FILE media/scan%2520A.txt''');
      final scan = utf8.encode('literal percent');
      final zip = Archive()
        ..addFile(ArchiveFile.bytes('gedcom.ged', ged))
        ..addFile(ArchiveFile.bytes('media/scan%20A.txt', scan));
      for (final copy in [
        readExchange(ZipEncoder().encodeBytes(zip), 'test.gdz'),
        readExchange(ged, 'test.ged', sidecars: {'media/scan%20A.txt': scan}),
      ]) {
        expect(copy.atlas.people['I']!.media, isEmpty);
        expect(copy.warnings, {'FILE · media/scan%20A.txt': 1});
        expect(
          copy.atlas.people['J']!.media.single,
          copy.atlas.media.single['id'],
        );
        expect(copy.atlas.media.single['name'], 'scan%20A.txt');
      }
      final picked = readExchange(
        ged,
        'test.ged',
        sidecars: {'media/scan%20A.txt': scan},
        sidecarsByReference: true,
      );
      expect(picked.atlas.people['I']!.media, hasLength(1));
      expect(picked.atlas.people['J']!.media, isEmpty);
    },
  );

  test('An inline 5.5.1 multimedia title may be a sibling of FILE', () {
    final t = readExchange(
      _ged('''0 @I@ INDI
1 OBJE
2 FILE scan
3 FORM jpg
2 TITL Rodinný portrét
2 NOTE Matka s dětmi''', legacy: true),
      'test.ged',
      sidecars: {
        'scan': Uint8List.fromList([1, 2, 3]),
      },
    );
    expect(t.warnings, isEmpty);
    final m = t.atlas.media.single;
    expect(m['name'], 'Rodinný portrét.jpg');
    expect(m['caption'], 'Matka s dětmi');
    expect(t.atlas.people['I']!.media, [m['id']]);
  });

  test('Malformed family references appear in the transfer report', () {
    final t = readExchange(
      _ged('''0 @P@ INDI
0 @F@ FAM
1 HUSB P
1 WIFE @P@
1 CHIL @invalid'''),
      'test.ged',
    );
    expect(t.atlas.families.single.parents, ['P']);
    expect(t.atlas.families.single.children, isEmpty);
    expect(t.warnings.keys, containsAll([contains('HUSB'), contains('CHIL')]));
  });

  test('A literal zero width no-break space survives a multiline note', () {
    const note = 'Jan\ufeffNovák\n@přepis';
    final t = readExchange(
      _ged('0 @I@ INDI\n1 NOTE Jan\ufeffNovák\n2 CONT @@přepis'),
      'tree.ged',
    );
    expect(t.atlas.people.values.single.note, note);
  });

  test('Strom rejects references that identify two different people', () {
    expect(
      () => _strom({
        '1': {'id': 'A', 'firstName': 'Anna'},
        '2': {'id': '1', 'firstName': 'Boris'},
        'C': {
          'parentIds': ['1'],
        },
      }),
      throwsFormatException,
    );
  });

  test('Strom derives missing photo suffixes from the embedded image', () {
    final t = _strom({
      'A': {'photo': 'data:image/png;base64,QQ=='},
      'B': {'photo': 'data:image/jpeg;base64,Qg==', 'photoOriginalName': 'Eva'},
      'C': {'photo': 'data:image/gif;base64,Qw==', 'photoOriginalName': ''},
    });
    expect(t.atlas.media.map((m) => m['name']), [
      'photo.png',
      'Eva.jpg',
      'photo.gif',
    ]);
    expect(t.warnings, isEmpty);
  });

  test(
    'GEDZIP shares identical file bytes while keeping object metadata distinct',
    () {
      final t = Transfer(Atlas('Test'), 'test')
        ..attach('první.pdf', [1, 2, 3])
        ..attach('druhý.pdf', [1, 2, 3]);
      t.atlas.media.first['caption'] = 'Svědek';
      t.atlas.media.last['caption'] = 'Nevěsta';
      final zipped = writeGed(t.atlas, bundle: true, bytes: (h) => t.blobs[h]!);
      final files = ZipDecoder().decodeBytes(zipped).files;
      expect(files.where((f) => f.name.endsWith('.pdf')), hasLength(1));
      final copy = readExchange(zipped, 'tree.gdz');
      expect(copy.atlas.media.map((m) => m['name']), [
        'první.pdf',
        'druhý.pdf',
      ]);
      expect(copy.atlas.media.map((m) => m['caption']), ['Svědek', 'Nevěsta']);
      expect(copy.blobs, t.blobs);
    },
  );

  test(
    'GEDZIP counts uncompressed data and the tree before offering a file',
    () {
      final t = Transfer(Atlas('Test'), 'test')
        ..attach('první.pdf', [1, 2, 3])
        ..attach('druhý.txt', [1, 2, 3]);
      Uint8List pack(int maxSize) => writeGed(
        t.atlas,
        bundle: true,
        maxBundleBytes: maxSize,
        bytes: (h) => t.blobs[h]!,
      );
      final zip = ZipDecoder().decodeBytes(pack(100000));
      expect(zip.files, hasLength(3));
      final size = zip.files.fold<int>(0, (total, f) => total + f.size);
      final copy = readExchange(pack(size), 'test.gdz');
      expect(copy.atlas.media.map((m) => m['name']), [
        'první.pdf',
        'druhý.txt',
      ]);
      expect(() => pack(size - 1), throwsFormatException);
      expect(() => pack(5), throwsFormatException);
    },
  );

  test('Strom reports self links instead of silently dropping them', () {
    final t = _strom(
      {
        'A': {
          'childIds': ['A'],
          'parentIds': ['A'],
        },
      },
      {
        'f': {
          'person1Id': 'A',
          'childIds': ['A'],
        },
      },
    );
    expect(t.warnings, {'Strom · A → A': 3});
    expect(t.atlas.families.every((f) => f.children.isEmpty), isTrue);
  });

  test(
    'Strom handles numeric identifiers consistently in all family fields',
    () {
      final t = _strom(
        {
          'a': {
            'id': 12,
            'childIds': [14],
          },
          'b': {'id': 13},
          'c': {
            'id': 14,
            'parentIds': [12, 13],
          },
        },
        {
          'f': {
            'id': 5,
            'person1Id': 12,
            'person2Id': 13,
            'childIds': [14],
          },
        },
      );
      expect(t.warnings, isEmpty);
      expect(t.atlas.families.single.parents, ['12', '13']);
      expect(t.atlas.families.single.children, {'14': 'birth'});
    },
  );

  test('Strom retains the marriage of unnamed parents with an only child', () {
    final t = _strom(
      {'C': {}},
      {
        'f': {
          'person1Id': 'missing',
          'marriageDate': '1900',
          'childIds': ['C'],
        },
      },
    );
    expect(t.warnings.keys, contains('Missing person · missing'));
    final a = Atlas.read(t.atlas.toJson())..reconcileParentLinks();
    expect(a.families.single.date, '1900');
    expect(a.families.single.unnamedParents, isTrue);
    expect(a.families.single.children.keys, ['C']);
  });

  test(
    'Strom checks both partnership and individual links before pairing parents',
    () {
      final t = _strom(
        {
          'A': {},
          'B': {},
          'C': {},
          'D': {
            'parentIds': ['B', 'C'],
          },
        },
        {
          'f': {
            'person1Id': 'A',
            'childIds': ['D'],
          },
        },
      );
      final a = Atlas.read(t.atlas.toJson())..reconcileParentLinks();
      expect(
        a.families.map((f) => f.parents.single),
        unorderedEquals(['A', 'B', 'C']),
      );
      expect(a.families.every((f) => f.children.containsKey('D')), isTrue);
      expect(t.warnings.keys, contains('parents > 2 · D'));
    },
  );
}
