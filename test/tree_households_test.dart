import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('A row boundary does not scatter siblings and their partners', () {
    final atlas = Atlas('Boundaries');
    for (final entry in {
      'parent': 1880,
      'rowStart': 1908,
      'first': 1925,
      'other': 1930,
      'second': 1932,
      'third': 1940,
      'partner': 1934,
      'otherParent': 1882,
      'child': 1965,
    }.entries) {
      atlas.people[entry.key] = Person(
        entry.key,
        entry.key,
        '',
        events: [event('BIRT', entry.value.toString())],
      );
    }
    atlas.families.addAll([
      Family(
        'siblings',
        ['parent'],
        children: {'first': 'birth', 'second': 'adopted', 'third': 'birth'},
      ),
      Family('otherFamily', ['otherParent'], children: {'other': 'birth'}),
      Family('next', ['second', 'partner'], children: {'child': 'birth'}),
    ]);
    final original = atlas.toJson().toString();
    final plan = TreePlan(atlas, null);
    final p = plan.points;
    const household = ['first', 'second', 'partner', 'third'];
    final y = p['first']!.dy;
    expect(household.map((id) => p[id]!.dy), everyElement(y));
    final xs = [for (final id in household) p[id]!.dx]..sort();
    expect(p['other']!.dy, y);
    expect(p['other']!.dx, isNot(inInclusiveRange(xs.first, xs.last)));
    expect((p['second']!.dx - p['partner']!.dx).abs(), lessThan(xStep));
    expect(p['parent']!.dy, lessThan(y));
    expect(p['child']!.dy, greaterThan(y));
    expect(TreePlan(atlas, null).points, p);
    expect(atlas.toJson().toString(), original);
  });

  test('Sibling alignment respects an intervening parent and child', () {
    final atlas = Atlas('Constraints');
    for (final (id, year) in [
      ('p', 1900),
      ('a', 1925),
      ('b', 1946),
      ('spouse', 1946),
      ('inLaw', 1926),
      ('child', 1945),
    ]) {
      atlas.people[id] = Person(id, id, '', events: [event('BIRT', '$year')]);
    }
    atlas.families.addAll([
      Family('s', ['p'], children: {'a': 'birth', 'b': 'birth'}),
      Family('a1', ['a'], children: {'child': 'birth'}),
      Family('b1', ['b', 'spouse']),
      Family('b2', ['inLaw'], children: {'spouse': 'birth'}),
    ]);
    final p = TreePlan(atlas, null).points;
    expect(p['a']!.dy, lessThan(p['child']!.dy));
    expect(p['inLaw']!.dy, lessThan(p['b']!.dy));
    expect(p['a']!.dy, lessThan(p['b']!.dy));
  });
}
