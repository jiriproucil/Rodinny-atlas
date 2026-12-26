import 'dart:convert';

import 'package:family_atlas/agent_people.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Atlas atlas;
  setUp(() => atlas = demonstration(false)..revision = 7);

  test('Overview counts separate shared media and journal files', () {
    atlas.media.add({'id': 'photo', 'name': 'portrait.jpg', 'hash': 'a'});
    atlas.journal.single['files'] = [
      {'id': 'file', 'name': 'note.pdf', 'hash': 'b'},
    ];
    atlas.validate();
    expect(agentOverview(atlas, 'A'), {
      'projectId': 'A',
      'projectTitle': atlas.title,
      'revision': 7,
      'counts': {
        'people': 17,
        'families': 9,
        'events': 32,
        'sources': 1,
        'citations': 1,
        'findings': 1,
        'media': 1,
        'findingFiles': 1,
      },
    });
  });

  test('Search accepts reversed names, maiden, life years and birthplace', () {
    final person = atlas.people['p5']!..maiden = 'Krejčová';
    person.birth!['place'] = 'Žďár nad Sázavou';
    const query = 'Kralova, 1963 zdar KREJCOVA   anezka 1881';
    expect(agentMatches(atlas, query).single, person);
    final result = agentSearch(atlas, 'A', query);
    expect(result['people'].single['id'], person.id);
    expect(result['people'].single.containsKey('note'), isFalse);
    expect(agentMatches(atlas, 'Anežka 1905'), isEmpty);
    final first = agentSearch(atlas, 'A', '  ', limit: 1);
    expect(first['total'], atlas.people.length);
    expect(first['nextOffset'], 1);
    final rest = agentSearch(atlas, 'A', '', offset: 1);
    expect(rest['nextOffset'], isNull);
    expect(rest['people'].first['id'], 'p1');
  });

  test('Route preserves adoptive links and distinguishes unrelated people', () {
    final route = agentRoute(atlas, 'A', 'p9', 'p0');
    final people = records(route['people']);
    expect(route['connected'], isTrue);
    expect(people.map((p) => p['id']), ['p9', 'p4', 'p0']);
    expect(people.first['links'], isEmpty);
    expect(people[1]['links'].single, {
      'fromId': 'p9',
      'familyId': atlas.families.last.id,
      'role': 'parent',
      'kind': 'adopted',
    });
    expect(people.last['links'].single['kind'], 'birth');
    final unconnected = agentRoute(atlas, 'A', 'p9', 'p16');
    expect(unconnected['connected'], isFalse);
    expect(unconnected['people'], isEmpty);
    expect(agentRoute(atlas, 'A', 'p9', 'p9')['people'].single['id'], 'p9');
  });

  test('Route labels partners, explicit siblings and children', () {
    atlas.families.add(
      Family('sib', [], children: {'p1': 'unknown', 'p15': 'unknown'}),
    );
    final people = records(agentRoute(atlas, 'A', 'p0', 'p16')['people']);
    expect(people.skip(1).map((p) => p['links'].single['role']), [
      'partner',
      'sibling',
      'child',
    ]);
    expect(people[2]['links'].single.containsKey('kind'), isFalse);
  });

  test('Branch follows only parentage, paginates and respects depth', () {
    final branch = agentBranch(atlas, 'A', 'p4', 'descendants', depth: 1);
    expect(branch['total'], 2);
    expect(branch['people'].last['links'].single['kind'], 'adopted');
    expect(branch['people'].last['links'].single['role'], 'child');
    final ancestors = agentBranch(
      atlas,
      'A',
      'p9',
      'ancestors',
      depth: 1,
      limit: 2,
    );
    expect(ancestors['total'], 3);
    expect(ancestors['nextOffset'], 2);
    final last = agentBranch(
      atlas,
      'A',
      'p9',
      'ancestors',
      depth: 1,
      offset: 2,
    );
    expect(last['people'].single['id'], 'p4');
    expect(last['people'].single['links'].single['role'], 'parent');
    expect(last['nextOffset'], isNull);
  });

  test('Branch keeps shared paths once and terminates on imported cycles', () {
    atlas.families.addAll([
      Family('also', ['p9'], children: {'p10': 'unknown'}),
      Family('cycle', ['p10'], children: {'p4': 'birth'}),
    ]);
    final before = jsonEncode(atlas.toJson());
    final result = agentBranch(atlas, 'A', 'p4', 'descendants', depth: 10);
    final people = records(result['people']);
    expect(people.map((p) => p['id']), ['p7', 'p9', 'p10', 'p12']);
    expect(people[2]['generation'], 2);
    expect(records(people[2]['links']).map((l) => l['fromId']), ['p7', 'p9']);
    expect(result['revision'], 7);
    expect(jsonEncode(atlas.toJson()), before);
  });

  test('Bad IDs, direction, depth and page options fail explicitly', () {
    for (final request in [
      () => agentRoute(atlas, 'A', 'p1', 'missing'),
      () => agentBranch(atlas, 'A', 'missing', 'ancestors'),
      () => agentBranch(atlas, 'A', 'p1', 'other'),
      () => agentBranch(atlas, 'A', 'p1', 'ancestors', depth: 0),
      () => agentBranch(atlas, 'A', 'p1', 'ancestors', depth: 11),
      () => agentBranch(atlas, 'A', 'p1', 'ancestors', limit: 0),
      () => agentSearch(atlas, 'A', '', limit: 101),
      () => agentSearch(atlas, 'A', '', offset: -1),
    ]) {
      expect(request, throwsFormatException);
    }
  });
}
