import 'dart:convert';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final version in ['5.5.1', '7.0']) {
    test('GEDCOM $version does not rebuild a disproven union on open', () {
      final result = readExchange(
        utf8.encode('''0 HEAD
1 GEDC
2 VERS $version
0 @A@ INDI
1 NAME Anna
0 @B@ INDI
1 NAME Boris
0 @C@ INDI
1 NAME Cyril
1 FAMC @F@
2 PEDI BIRTH
2 NOTE Původní domněnka
1 FAMC @F@
2 STAT DISPROVEN
2 NOTE Vyvráceno v matrice
1 FAMC @P@
2 PEDI ADOPTED
1 FAMC @Q@
2 PEDI ADOPTED
0 @D@ INDI
1 NAME Dana
0 @P@ FAM
1 HUSB @B@
1 CHIL @C@
1 CHIL @D@
0 @F@ FAM
1 HUSB @B@
1 WIFE @A@
1 MARR Y
1 CHIL @C@
0 @Q@ FAM
1 WIFE @A@
1 CHIL @C@
1 CHIL @D@
0 TRLR'''),
        'sample.ged',
      );
      expect(result.warnings.keys.single, contains('DISPROVEN'));
      final note = result.atlas.journal.single['note'];
      expect(note, contains('PEDI · birth'));
      expect(note, contains('Původní domněnka'));
      expect(note, contains('Vyvráceno v matrice'));
      void check(Atlas atlas) {
        atlas.reconcileParentLinks();
        final c = atlas.people.values.singleWhere((p) => p.name == 'Cyril');
        final d = atlas.people.values.singleWhere((p) => p.name == 'Dana');
        final union = atlas.families.singleWhere((f) => f.hasMarriage);
        expect(union.children, {d.id: 'unknown'});
        final links = atlas.families.where((f) => f.children.containsKey(c.id));
        expect(
          links.map((f) => atlas.people[f.parents.single]!.name),
          unorderedEquals(['Anna', 'Boris']),
        );
        for (final f in links) {
          expect(f.children, {c.id: 'adopted'});
        }
      }

      final opened = Atlas.read(result.atlas.toJson());
      check(opened);
      final data = writeGed(
        opened,
        v7: version == '7.0',
        bytes: (_) => throw StateError('No media'),
      );
      check(readExchange(data, 'copy.ged').atlas);
    });

    test('GEDCOM $version excludes disproven links even with CHIL', () {
      final result = readExchange(
        utf8.encode('''0 HEAD
1 GEDC
2 VERS $version
0 @A@ INDI
1 NAME Jan /Novák/
0 @B@ INDI
1 NAME Eva /Nová/
0 @C@ INDI
1 NAME Tomáš /Nový/
1 FAMC @F@
2 PEDI BIRTH
2 STAT ${version == '5.5.1' ? 'disproven' : 'DISPROVEN'}
2 NOTE Jiná rodina
1 FAMC @F@
1 FAMC @G@
2 PEDI ADOPTED
0 @D@ INDI
0 @F@ FAM
1 HUSB @A@
1 CHIL @C@
1 CHIL @D@
0 @G@ FAM
1 WIFE @B@
1 CHIL @C@
0 TRLR'''),
        'sample.ged',
      );
      final atlas = Atlas.read(result.atlas.toJson())..reconcileParentLinks();
      expect(atlas.people, hasLength(4));
      expect(atlas.families.first.children, {'D': 'unknown'});
      expect(atlas.families.last.children, {'C': 'adopted'});
      expect(atlas.siblingsOf('C'), isEmpty);
      expect(result.warnings.keys.single, contains('DISPROVEN'));
      expect(atlas.journal.single['note'], contains('Jiná rodina'));
      expect(atlas.journal.single['note'], contains('Jan Novák'));
      expect(atlas.journal.single['note'], contains('Tomáš Nový'));
    });

    test('GEDCOM $version does not leave a disproven one-parent family', () {
      final result = readExchange(
        utf8.encode('''0 HEAD
1 GEDC
2 VERS $version
0 @P@ INDI
0 @C@ INDI
1 FAMC @F@
1 FAMC @F@
2 STAT DISPROVEN
0 @F@ FAM
1 HUSB @P@
0 TRLR'''),
        'sample.ged',
      );
      expect(result.atlas.families, isEmpty);
      expect(result.atlas.journal, hasLength(1));
    });
  }

  for (final format in ['5.5.1', '7.0', 'GEDZIP']) {
    Atlas copy(Atlas atlas) {
      atlas.validate();
      final bundle = format == 'GEDZIP';
      final data = writeGed(
        atlas,
        v7: format != '5.5.1',
        bundle: bundle,
        bytes: (_) => throw StateError('No media'),
      );
      final result = readExchange(data, bundle ? 'sample.gdz' : 'sample.ged');
      expect(result.warnings, isEmpty);
      return result.atlas;
    }

    test('$format keeps marriage confirmation independent of its date', () {
      final atlas = Atlas('Test')
        ..people['p'] = Person('p', 'Eva', 'Test')
        ..families.addAll([
          Family('f', ['p'], date: '1900', marriageAffirmed: true),
          Family('g', ['p'], datePhrase: 'v létě', marriageAffirmed: true),
          Family('h', ['p'], date: '1901'),
        ]);
      final families = copy(atlas).families;
      expect(families.map((f) => f.marriageAffirmed), [true, true, false]);
      expect(families.map((f) => f.dateLabel), ['1900', 'v létě', '1901']);
    });

    test('$format accepts an untitled source and an event without a place', () {
      final atlas = Atlas('Test')
        ..people['p'] = Person(
          'p',
          'Eva',
          'Test',
          events: [
            {
              'id': 'e',
              'type': 'BIRT',
              'date': '1900',
              'citations': ['c'],
            },
          ],
        )
        ..sources.add({'id': 's', 'ref': 'N 12'})
        ..citations.add({'id': 'c', 'source': 's', 'page': '11'});
      final result = copy(atlas);
      expect(result.people.values.single.birth!['date'], '1900');
      expect(result.sources.single['ref'], 'N 12');
      expect(result.citations.single['page'], '11');
    });
  }
}
