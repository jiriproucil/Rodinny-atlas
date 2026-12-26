import 'dart:convert';
import 'dart:typed_data';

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
  test('Strom preserves parentage without choosing a marriage, and respects a named union', () {
    final result = readExchange(
      utf8.encode(
        jsonEncode({
          'version': 11,
          'persons': {
            'A': {'firstName': 'A'},
            'B': {'firstName': 'B'},
            for (final c in ['C', 'D'])
              c: {
                'firstName': c,
                'parentIds': ['A', 'B'],
              },
          },
          'partnerships': {
            for (final year in ['1970', '1990'])
              year: {
                'id': year,
                'person1Id': 'A',
                'person2Id': 'B',
                'childIds': [if (year == '1990') 'D'],
                'marriageDate': year,
              },
          },
        }),
      ),
      'test.json',
    );
    expect(result.warnings.keys.single, contains('C'));
    final copy = Atlas.read(result.atlas.toJson())..reconcileParentLinks();
    expect(
      copy.families
          .where((f) => f.children.containsKey('C'))
          .expand((f) => f.parents),
      unorderedEquals(['A', 'B']),
    );
    expect(copy.families.singleWhere((f) => f.id == '1970').children, isEmpty);
    expect(copy.families.singleWhere((f) => f.id == '1990').children, {
      'D': 'birth',
    });
  });

  test('GEDZIP names the corrupt attachment when verifying export bytes', () {
    final t = Transfer(Atlas('Test'), 'test')..attach('kniha.pdf', [1, 2]);
    expect(
      () => writeGed(
        t.atlas,
        bundle: true,
        bytes: (_) => Uint8List.fromList([1, 3]),
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'name',
          contains('kniha.pdf'),
        ),
      ),
    );
  });

  test('GEDZIP rejects two primary entries even if each CRC is valid', () {
    final data = ZipEncoder().encodeBytes(
      Archive()
        ..addFile(
          ArchiveFile.string(
            'gedcom.ged',
            '0 HEAD\n1 GEDC\n2 VERS 7.0\n0 TRLR\n',
          ),
        )
        ..addFile(
          ArchiveFile.string(
            'second.ged',
            '0 HEAD\n1 GEDC\n2 VERS 7.0\n0 TRLR\n',
          ),
        ),
    );
    final matches = 'second.ged'.allMatches(latin1.decode(data)).toList();
    expect(matches, hasLength(2));
    for (final m in matches) {
      data.setRange(m.start, m.end, ascii.encode('gedcom.ged'));
    }
    expect(
      () => readExchange(data, 'test.gdz'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'name',
          contains('gedcom.ged'),
        ),
      ),
    );
  });

  test('Legacy paths offer both spellings while GEDCOM 7 decodes the URI once', () {
    const ref = 'media/scan%20A.jpg';
    const names = ['scan%20A.jpg', 'scan A.jpg'];
    expect(gedSidecarCandidates([ref], names, legacy: true)[ref], [0, 1]);
    expect(gedSidecarCandidates([ref], names, legacy: false)[ref], [1]);
    const escaped = 'media/scan%2520A.jpg';
    expect(gedSidecarCandidates([escaped], names, legacy: false)[escaped], [0]);
    final bytes = utf8.encode(
      '0 HEAD\n1 GEDC\n2 VERS 7.0\n0 @M@ OBJE\n1 FILE $escaped\n2 FORM image/jpeg\n0 TRLR\n',
    );
    final skip = readExchange(
      bytes,
      'x.ged',
      sidecars: {ref: Uint8List(1)},
      sidecarsByReference: true,
    );
    expect(skip.atlas.media, isEmpty);
    expect(skip.warnings.keys.single, contains(escaped));
    final selected = readExchange(
      bytes,
      'x.ged',
      sidecars: {escaped: Uint8List(1)},
      sidecarsByReference: true,
    );
    expect(selected.atlas.media.single['name'], 'scan%20A.jpg');
  });

  test('A later known pedigree wins over a blank, conflicting explicit kinds stay unresolved', () {
    Transfer input(String links) =>
        _ged('0 @C@ INDI\n$links\n0 @F@ FAM\n1 CHIL @C@');
    final known = input('1 FAMC @F@\n1 FAMC @F@\n2 PEDI ADOPTED');
    expect(known.warnings, isEmpty);
    expect(known.atlas.families.single.children['C'], 'adopted');
    final conflict = input(
      '1 FAMC @F@\n2 PEDI BIRTH\n1 FAMC @F@\n2 PEDI ADOPTED\n1 FAMC @F@\n2 PEDI BIRTH',
    );
    expect(conflict.atlas.families.single.children['C'], 'unknown');
    expect(conflict.warnings.keys.single, contains('birth / adopted'));
  });

  test('Shared notes honor the version and do not resolve escaped text', () {
    final old = _ged(
      '0 @N@ NOTE Original\n1 CONT Note\n0 @A@ INDI\n1 NOTE @N@\n1 NOTE @@N@@',
      legacy: true,
    );
    expect(old.warnings, isEmpty);
    expect(old.atlas.people['A']!.note, 'Original\nNote\n@N@');
    final modern = _ged(
      '0 @N@ SNOTE Original\n0 @A@ INDI\n1 NOTE @@N@\n1 SNOTE @N@\n1 SNOTE @A@',
    );
    expect(modern.atlas.people['A']!.note, '@N@\nOriginal');
    expect(modern.warnings.keys.single, contains('@A@'));
  });

  test('Unresolved repository should retain the reference and warn', () {
    final source = _ged('0 @S@ SOUR\n1 TITL Book\n1 REPO @R@\n2 CALN X-42');
    expect(source.atlas.sources.single['archive'], '');
    expect(source.atlas.sources.single['ref'], 'X-42');
    expect(source.warnings.keys.single, contains('@R@'));
  });

  for (final v7 in [true, false]) {
    test(
      'Sibling groups, unnamed parents, labels and details round-trip independently (v7=$v7)',
      () {
        final a = Atlas('Test')
          ..people['A'] = Person(
            'A',
            'Anna',
            'Test',
            events: [
              event('BIRT', '1950')..['detail'] = 'From the census',
              event('EVEN', '1970')
                ..addAll({'classification': 'Sports', 'detail': 'Swimming'}),
            ],
          )
          ..people['B'] = Person('B', 'Eva', 'Test')
          ..families.addAll([
            Family('siblings', [], children: {'A': 'unknown', 'B': 'unknown'}),
            Family(
              'parents',
              [],
              children: {'B': 'adopted'},
              unnamedParents: true,
            ),
          ]);
        final data = writeGed(
          a,
          v7: v7,
          bytes: (_) => throw StateError('No media'),
        );
        final copy = readExchange(data, 'test.ged');
        expect(copy.warnings, isEmpty);
        expect(
          copy.atlas.families.where((f) => f.siblingGroup).single.children,
          hasLength(2),
        );
        expect(
          copy.atlas.families
              .where((f) => f.unnamedParents)
              .single
              .children
              .values
              .single,
          'adopted',
        );
        final events = copy.atlas.people.values.first.events;
        expect(events.first['classification'], '');
        expect(events.first['detail'], 'From the census');
        expect(events.last['classification'], 'Sports');
        expect(events.last['detail'], 'Swimming');
      },
    );
  }
}
