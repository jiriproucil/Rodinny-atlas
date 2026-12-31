import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree_ancestry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Without a side all ancestors on both sides are included', () {
    final tree = TreeAncestry(demonstration(false));
    expect(tree.parentsOf('p10'), ['p7', 'p8']);
    expect(tree.ancestors('p10'), {
      'p10',
      'p7',
      'p8',
      'p4',
      'p5',
      'p13',
      'p14',
      'p0',
      'p1',
      'p2',
      'p3',
    });
    expect(tree.ancestors('missing'), isEmpty);
  });

  test('A line follows only the selected parent role at every step', () {
    final tree = TreeAncestry(demonstration(false));
    expect(tree.ancestors('p10', ParentSide.paternal), {
      'p10',
      'p7',
      'p4',
      'p0',
    });
    expect(tree.ancestors('p12', ParentSide.maternal), {
      'p12',
      'p10',
      'p8',
      'p14',
    });
    expect(tree.ancestors('p16', ParentSide.paternal), {'p16'});
    expect(tree.ancestors('p16', ParentSide.maternal), {'p16', 'p15'});
  });

  test('Parent roles use recorded sex and retain separate family links', () {
    final data = demonstration(false);
    data.people['u'] = Person('u', 'Unknown', '');
    data.families.insert(
      0,
      Family('unknown', ['u'], children: {'p9': 'unknown'}),
    );
    data.families.add(Family('repeat', ['p4'], children: {'p9': 'adopted'}));
    final tree = TreeAncestry(data);
    expect(tree.parentsOf('p9'), ['p6', 'p4', 'p5', 'u']);
    expect(tree.parentsOf('p9', ParentSide.paternal), ['p6', 'p4']);
    expect(tree.parentsOf('p9', ParentSide.maternal), ['p5']);
    expect(tree.ancestors('p9', ParentSide.paternal), {'p9', 'p6', 'p4', 'p0'});
    expect(tree.ancestors('p9', ParentSide.maternal), {'p9', 'p5', 'p3'});
    expect(tree.ancestors('p9'), {
      'p9',
      'p6',
      'p4',
      'p5',
      'u',
      'p0',
      'p1',
      'p2',
      'p3',
    });
  });

  test('Default root has the longest ancestry, with stable candidate ties', () {
    final tree = TreeAncestry(demonstration(false));
    expect(tree.defaultRoot(), 'p12');
    expect(tree.defaultRoot(['missing', 'p8', 'p7', 'p9']), 'p7');
    expect(tree.defaultRoot(['p9', 'p7', 'p8']), 'p9');
    expect(tree.defaultRoot(['missing']), isNull);
    expect(TreeAncestry(Atlas('Empty')).defaultRoot(), isNull);
  });

  test(
    'Very deep ancestry and malformed cycles terminate without recursion',
    () {
      final data = Atlas('Deep tree');
      const last = 10000;
      for (var i = 0; i <= last; i++) {
        data.people['$i'] = Person('$i', 'Person $i', '', sex: 'M');
        if (i > 0) {
          data.families.add(
            Family('f$i', ['${i - 1}'], children: {'$i': 'birth'}),
          );
        }
      }
      final tree = TreeAncestry(data);
      expect(tree.defaultRoot(), '$last');
      expect(tree.ancestors('$last'), hasLength(last + 1));
      data.families.add(Family('loop', ['$last'], children: {'0': 'birth'}));
      final cycle = TreeAncestry(data);
      expect(cycle.defaultRoot(), '0');
      expect(
        cycle.ancestors('$last', ParentSide.paternal),
        hasLength(last + 1),
      );
    },
  );
}
