import 'dart:convert';

import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/agent_people.dart';
import 'package:family_atlas/assistant.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Atlas fixture() => Atlas('Example')
    ..people.addAll({
      for (final id in ['a', 'b', 'c', 'd']) id: Person(id, id, ''),
    });
  final conflict = throwsA(isA<FamilyLinkConflict>());

  test(
    'Linking a family cannot move children away from a recorded marriage',
    () {
      for (final parents in [
        {'a'},
        {'a', 'b'},
      ]) {
        final original = Family(
          'original',
          ['a'],
          date: '1900',
          children: {'c': 'adopted'},
        );
        final selected = Family('selected', parents.toList(), date: '1910');
        final atlas = fixture()..families.addAll([original, selected]);
        final before = jsonEncode(atlas.toJson());
        expect(
          () => atlas.connectFamily(
            parents,
            {'d', 'c'},
            'birth',
            targetFamily: selected,
            marriageDate: '1911',
          ),
          conflict,
        );
        expect(jsonEncode(atlas.toJson()), before);
      }
    },
  );

  test(
    'Completing parentage checks cycles and ambiguous unions before mutating',
    () {
      final family = Family('solo', ['a'], children: {'c': 'birth'});
      final atlas = fixture()
        ..families.addAll([
          family,
          Family('next', ['c'], children: {'d': 'birth'}),
          Family('pair1', ['a', 'b'], date: '1980'),
          Family('pair2', ['b', 'a'], date: '1984'),
        ]);
      final before = jsonEncode(atlas.toJson());
      expect(
        () => atlas.completeParentsForChild(family, 'd', 'c'),
        throwsA(
          isA<FamilyLinkConflict>().having(
            (e) => e.issue,
            'cycle',
            FamilyLinkIssue.cycle,
          ),
        ),
      );
      expect(() => atlas.completeParentsForChild(family, 'b', 'c'), conflict);
      expect(jsonEncode(atlas.toJson()), before);
      atlas.completeParentsForChild(family, 'b', 'c', unionId: 'pair2');
      expect(atlas.families.last.children, {'c': 'birth'});
    },
  );

  test(
    'Legacy multi-parent marriage without a date remains a research lead',
    () {
      final source = fixture()
        ..families.add(
          Family('legacy', ['a', 'b', 'c'], marriageAffirmed: true),
        );
      final converted = Atlas.read(source.toJson());
      expect(converted.journal.single['note'], 'a · b · c');
      expect(converted.journal.single['status'], 'pending');
      expect(converted.families.any((f) => f.hasMarriage), isFalse);
      expect(Atlas.read(converted.toJson()).journal, converted.journal);
    },
  );

  test(
    'Person identifiers must round-trip without aliasing or blank links',
    () {
      final atlas = fixture();
      atlas.people['wrong'] = Person('b', 'Ben', '');
      expect(atlas.validate, throwsFormatException);
      atlas.people.remove('wrong');
      atlas.people['  '] = Person('  ', 'Unknown', '');
      expect(atlas.validate, throwsFormatException);
      atlas.people[''] = Person('', 'Child', '');
      atlas.families.add(Family('f', ['  '], children: {'': 'birth'}));
      atlas.journal.add({'id': 'j', 'person': '  '});
      final original = atlas.toJson();
      final before = jsonEncode(original);
      final fixed = Atlas.read(original);
      expect(
        fixed.people[fixed.families.single.parents.single]!.given,
        'Unknown',
      );
      expect(
        fixed.people[fixed.families.single.children.keys.single]!.given,
        'Child',
      );
      expect(fixed.journal.single['subject'], contains('Unknown'));
      expect(Atlas.read(original).toJson(), fixed.toJson());
      expect(jsonEncode(original), before);
    },
  );

  test('Large sibling groups support direct routes without a dense graph', () {
    final atlas = fixture();
    final children = <String, String>{};
    for (var i = 0; i < 10000; i++) {
      final key = 'x$i';
      atlas.people[key] = Person(key, key, '');
      children[key] = 'unknown';
    }
    atlas.families.addAll([
      Family('large', [], children: children),
      Family('named', ['x9999'], children: {'a': 'birth', 'b': 'birth'}),
    ]);
    expect(atlas.route('a', 'b'), ['a', 'x9999', 'b']);
    expect(atlas.route('x0', 'a'), ['x0', 'x9999', 'a']);
    expect(atlas.route('x0', 'c'), isEmpty);
    expect(atlas.route('missing', 'missing'), isEmpty);
    final route = agentRoute(atlas, 'example', 'x0', 'a');
    expect(route['people'][1]['links'].single['role'], 'sibling');
  });

  test(
    'Only occurrence events can be negated by N, including imported variants',
    () {
      final atlas = demonstration(false);
      final person = atlas.people['p12']!;
      final death = event('DEAT', '2022')..['value'] = ' n ';
      final occupation = event('OCCU', '')..['value'] = 'N';
      person.events.addAll([death, occupation]);
      expect(person.isDeceased, isFalse);
      expect(person.years, '1960 – …');
      Json enrich(Json e) => prepareProposal(atlas, 'P', {
        'projectId': 'P',
        'revision': 0,
        'personId': person.id,
        'event': {'id': e['id'], 'type': e['type'], 'place': 'Praha'},
        'citation': {'id': 'c1'},
      });
      expect(() => enrich(death), throwsFormatException);
      expect(death['place'], isEmpty);
      expect(enrich(occupation)['event']['place'], 'Praha');
      expect(occupation['value'], 'N');
    },
  );

  test(
    'Translation excludes non-answer text and rejects incomplete content',
    () async {
      Future<String> translate(List<Object> parts) => Gemini(
        'test',
        'model',
        clientFactory: () => MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'candidates': [
                  {
                    'finishReason': 'STOP',
                    'content': {'parts': parts},
                  },
                ],
              }),
            ),
            200,
          ),
        ),
      ).translate('Example', false);
      const extra = {'thought': true, 'text': 'Extra'};
      expect(
        await translate([
          extra,
          {'text': 'Řádek '},
          {'text': 'dva'},
        ]),
        'Řádek dva',
      );
      await expectLater(translate([extra]), throwsFormatException);
      await expectLater(
        translate([
          {'text': 'Partial'},
          {'text': 1},
        ]),
        throwsFormatException,
      );
    },
  );
}
