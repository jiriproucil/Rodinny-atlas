import 'dart:convert';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final version in ['5.5.1', '7.0']) {
    test(
      'GEDCOM $version checks all pedigree values within each family link',
      () {
        final result = readExchange(
          utf8.encode('''0 HEAD
1 GEDC
2 VERS $version
0 @A@ INDI
1 FAMC @F@
2 PEDI
2 PEDI ADOPTED
0 @B@ INDI
1 FAMC @F@
2 PEDI BIRTH
2 PEDI ADOPTED
1 FAMC @F@
2 PEDI BIRTH
0 @C@ INDI
1 FAMC @F@
2 PEDI foster
2 PEDI FOSTER
0 @F@ FAM
1 CHIL @A@
1 CHIL @B@
1 CHIL @C@
0 TRLR'''),
          'sample.ged',
        );
        expect(result.atlas.families.single.children, {
          'A': 'adopted',
          'B': 'unknown',
          'C': 'foster',
        });
        expect(result.warnings, {'FAMC/PEDI · B → F · birth / adopted': 1});
      },
    );
  }

  for (final format in ['5.5.1', '7.0', 'GEDZIP']) {
    test(
      '$format preserves Unicode separators in copied notes and citations',
      () {
        const text = 'První řádek\u2028druhý řádek\u2029další odstavec\n@opis';
        final a = Atlas('Test')
          ..people['p'] = Person('p', 'Eva', 'Test', note: text)
          ..sources.add({'id': 's', 'title': 'Zápis'})
          ..citations.add({'id': 'c', 'source': 's', 'text': text});
        final bundle = format == 'GEDZIP';
        final data = writeGed(
          a,
          v7: format != '5.5.1',
          bundle: bundle,
          bytes: (_) => throw StateError('No media'),
        );
        final result = readExchange(data, bundle ? 'sample.gdz' : 'sample.ged');
        expect(result.warnings, isEmpty);
        expect(result.atlas.people.values.single.note, text);
        expect(result.atlas.citations.single['text'], text);
      },
    );
  }
}
