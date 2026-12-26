import 'dart:convert';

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
  test('a WIFE field before HUSB keeps both roles when sex is unspecified', () {
    final t = _ged('''0 @A@ INDI
1 NAME První
0 @B@ INDI
1 NAME Druhý
0 @F@ FAM
1 WIFE @A@
1 HUSB @B@''');
    final exported = utf8.decode(
      writeGed(t.atlas, bytes: (hash) => t.blobs[hash]!),
    );
    expect(exported, contains('1 HUSB @I2@'));
    expect(exported, contains('1 WIFE @I1@'));
  });

  test('an ambiguous family never assigns a marriage to an arbitrary pair', () {
    final t = _ged('''0 @A@ INDI
1 NAME Antonín
0 @B@ INDI
1 NAME Blanka
0 @C@ INDI
1 NAME Cyril
0 @D@ INDI
1 NAME Dana
1 FAMC @F@
2 PEDI ADOPTED
0 @F@ FAM
1 HUSB @A@
1 WIFE @B@
1 HUSB @C@
1 CHIL @D@
1 MARR
2 DATE 1900''');
    expect(t.warnings.keys, contains('FAM/parents > 2 · F'));
    for (final copy in [
      t,
      for (final v7 in [true, false])
        readExchange(
          writeGed(t.atlas, v7: v7, bytes: (h) => t.blobs[h]!),
          'x.ged',
        ),
    ]) {
      final a = Atlas.read(copy.atlas.toJson())..reconcileParentLinks();
      final child = a.people.values.singleWhere((p) => p.name == 'Dana');
      final marriage = a.families.singleWhere((f) => f.hasMarriage);
      expect(marriage.parents, isEmpty);
      expect(marriage.date, '1900');
      expect(marriage.children.keys, [child.id]);
      final parents = a.families.where((f) => f.parents.isNotEmpty);
      expect(
        parents.map((f) => a.people[f.parents.single]!.name),
        unorderedEquals(['Antonín', 'Blanka', 'Cyril']),
      );
      for (final f in parents) {
        expect(f.separateParentage, isTrue);
        expect(f.children[child.id], 'adopted');
      }
    }
  });

  test('an ambiguous childless union leaves a separate research note', () {
    final t = _ged('''0 @A@ INDI
1 NAME Anna
0 @B@ INDI
1 NAME Boris
0 @C@ INDI
1 NAME Cyril
0 @F@ FAM
1 WIFE @A@
1 HUSB @B@
1 HUSB @C@
1 MARR
2 DATE 1901''');
    expect(t.atlas.families, isEmpty);
    final review = t.atlas.journal.single;
    expect(review['status'], 'pending');
    expect(review['title'], contains('1901'));
    for (final name in ['Anna', 'Boris', 'Cyril']) {
      expect(review['note'], contains(name));
    }
  });

  test(
    'read missing name parts without doubling or replacing explicit names',
    () {
      final people = _ged('''0 @A@ INDI
1 NAME
2 GIVN Jan
2 SURN Novák
2 NSFX ml.
0 @B@ INDI
1 NAME Eva Nová
2 GIVN Eva
2 SURN Nová
0 @C@ INDI
1 NAME /Nový/
2 GIVN Jiří
2 SURN Novotný
0 @D@ INDI
1 NAME Josef
2 SURN Černý
0 @E@ INDI
1 NAME Dr. Anna Holá
2 GIVN Anna
2 SURN Holá
0 @F@ INDI
1 NAME Martin Martin
2 GIVN Martin
2 SURN Martin
0 @G@ INDI
1 NAME Jana NOVÁ
2 GIVN Jana
2 SURN Nová
0 @H@ INDI
1 NAME Novák, Petr
2 GIVN Petr
2 SURN Novák''').atlas.people;
      expect(people['A']!.name, 'Jan Novák ml.');
      expect(people['B']!.given, 'Eva');
      expect(people['B']!.surname, 'Nová');
      expect(people['C']!.name, 'Jiří Nový');
      expect(people['D']!.name, 'Josef Černý');
      expect(people['E']!.name, 'Dr. Anna Holá');
      expect(people['F']!.name, 'Martin Martin');
      expect(people['F']!.surname, 'Martin');
      expect(people['G']!.name, 'Jana NOVÁ');
      expect(people['H']!.name, 'Novák, Petr');
    },
  );

  test('preserve interleaved shared notes and multiple citation excerpts', () {
    final t = _ged('''0 @S@ SOUR
1 TITL Matrika
0 @N@ SNOTE druhá
0 @I@ INDI
1 NOTE první
1 SNOTE @N@
1 NOTE třetí
1 BIRT
2 SOUR @S@
3 DATA
4 TEXT první strana
4 TEXT druhá strana
5 CONT pokračování''');
    for (final copy in [
      t,
      for (final v7 in [true, false])
        readExchange(
          writeGed(t.atlas, v7: v7, bytes: (h) => t.blobs[h]!),
          'x.ged',
        ),
    ]) {
      expect(copy.atlas.people.values.single.note, 'první\ndruhá\ntřetí');
      expect(
        copy.atlas.citations.single['text'],
        'první strana\ndruhá strana\npokračování',
      );
    }
  });

  test(
    'different inline 5.5.1 sources with a common first line stay distinct',
    () {
      final a = _ged('''0 @I@ INDI
1 BIRT
2 SOUR Kniha
3 CONT narozených
3 TEXT první
3 TEXT druhý
2 SOUR Kniha
3 CONT zemřelých
3 TEXT třetí''', legacy: true).atlas;
      expect(a.sources.map((s) => s['title']), [
        'Kniha\nnarozených',
        'Kniha\nzemřelých',
      ]);
      expect(a.citations.map((c) => c['text']), ['první\ndruhý', 'třetí']);
      expect(a.citations.map((c) => c['source']).toSet(), hasLength(2));
    },
  );

  test(
    'legacy GEDCOM preserves ordering across different attachment formats',
    () {
      final t = _ged('''0 @I@ INDI
1 _ATLAS_MEDIA @A@
1 OBJE @B@
1 _ATLAS_MEDIA @C@
0 @A@ _ATLAS_MEDIA
1 _FILE data:application/pdf;base64,QQ==
2 TITL a.pdf
0 @B@ OBJE
1 FILE data:image/jpeg;base64,Qg==
2 TITL b.jpg
0 @C@ _ATLAS_MEDIA
1 _FILE data:image/png;base64,Qw==
2 TITL c.png''', legacy: true);
      final a = t.atlas;
      final names = {for (final m in a.media) m['id']: m['name']};
      expect(a.people.values.single.media.map((id) => names[id]), [
        'a.pdf',
        'b.jpg',
        'c.png',
      ]);
    },
  );

  test(
    'Markdown stays readable for inline and extensionless files and GEDZIP',
    () {
      final t = readExchange(
        utf8.encode('''0 HEAD
1 GEDC
2 VERS 7.0
0 @I@ INDI
1 OBJE @A@
0 @A@ OBJE
1 FILE data:text/markdown;charset=utf-8;base64,IyBB
2 TITL přepis.markdown
1 FILE media/dopis
2 FORM text/markdown
0 TRLR'''),
        'test.ged',
        sidecars: {'media/dopis': utf8.encode('# B')},
      );
      final text = utf8.decode(writeGed(t.atlas, bytes: (h) => t.blobs[h]!));
      expect('2 FORM text/markdown'.allMatches(text), hasLength(2));
      final bundled = writeGed(
        t.atlas,
        bundle: true,
        bytes: (h) => t.blobs[h]!,
      );
      for (final copy in [t, readExchange(bundled, 'x.gdz')]) {
        expect(copy.atlas.media.map((m) => m['name']), [
          'přepis.markdown',
          'dopis.md',
        ]);
        expect(copy.blobs.values.map(utf8.decode), ['# A', '# B']);
      }
    },
  );
}
