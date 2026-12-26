import 'dart:convert';

import 'package:family_atlas/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Atlas example() => Atlas('Test')
    ..people.addAll({
      for (final id in ['a', 'b', 'c']) id: Person(id, id, ''),
    })
    ..families.addAll([
      Family('pair', ['a', 'b']),
      Family('single', ['a'], children: {'c': 'birth'}),
      Family(
        'separate',
        ['b'],
        children: {'c': 'birth'},
        separateParentage: true,
      ),
    ]);

  test('Malformed flags cannot silently collapse separate parentage', () {
    for (final key in [
      'separateParentage',
      'marriageAffirmed',
      'unnamedParents',
    ]) {
      final json = example().toJson();
      json['families'].last[key] = 'true';
      expect(() => Atlas.read(json), throwsFormatException, reason: key);
    }
    final opened = Atlas.read(example().toJson())..reconcileParentLinks();
    expect(opened.families, hasLength(3));
    expect(opened.families.first.children, isEmpty);
  });

  test(
    'Blank legacy family IDs are migrated consistently without mutating input',
    () {
      final input = example().toJson();
      input['families'].first['id'] = '   ';
      input['families'].last['id'] = '   ';
      final before = jsonEncode(input);
      final loaded = Atlas.read(input);
      expect(loaded.families.map((f) => f.id).toSet(), hasLength(3));
      expect(loaded.families.every((f) => f.id.trim().isNotEmpty), isTrue);
      expect(loaded.toJson(), Atlas.read(input).toJson());
      expect(jsonEncode(input), before);
      final invalid = example()..families.add(Family('  ', ['c']));
      expect(invalid.validate, throwsFormatException);
    },
  );

  test('Sibling groups survive unless every pair shares a parent', () {
    final a = Atlas('Test');
    final children = {for (var i = 0; i < 10000; i++) 'x$i': 'birth'};
    for (final id in ['p', ...children.keys]) {
      a.people[id] = Person(id, id, '');
    }
    final joint = Family('joint', ['p'], children: Map.of(children));
    a.families.addAll([joint, Family('siblings', [], children: children)]);
    joint.children.remove('x9999');
    a.pruneRedundantSiblingLinks();
    expect(a.families, hasLength(2));
    joint.children['x9999'] = 'birth';
    a.pruneRedundantSiblingLinks();
    expect(a.families.single, same(joint));
  });
}
