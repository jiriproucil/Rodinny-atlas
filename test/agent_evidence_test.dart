import 'dart:convert';

import 'package:family_atlas/agent_evidence.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Atlas atlas;
  setUp(() {
    atlas = demonstration(false)..revision = 7;
    atlas.media.addAll([
      {'id': 'm1', 'name': 'Kniha.pdf', 'hash': 'a'},
      {'id': 'm2', 'name': 'Snímek.jpg', 'caption': 'Křest', 'hash': 'b'},
      {'id': 'm3', 'name': 'List.jpg', 'hash': 'c'},
    ]);
    atlas.sources.first['media'] = ['m1'];
    atlas.sources.add({'id': 's2', 'title': 'Sčítání'});
    atlas.citations.first['media'] = ['m2'];
    atlas.citations.add({
      'id': 'c2',
      'source': 's1',
      'page': '19',
      'media': ['m1', 'm3'],
    });
    atlas.people['p5']!.birth!['citations'] = ['c1', 'c1'];
    atlas.journal.add({
      'id': 'j2',
      'title': 'Úkol',
      'remarks': 'Zjistit bydliště',
      'files': [
        {'id': 'jfile', 'name': 'Výtah.txt', 'hash': 'd'},
      ],
    });
    atlas.validate();
  });

  test('Catalogue searches the source, citations and linked files', () {
    for (final term in [' OBECNI ', 'frantiska', 'snimek', 'krest', 'kniha']) {
      final result = agentSources(atlas, 'A', term);
      expect(result['total'], 1, reason: term);
      final source = records(result['sources']).single;
      expect(source['id'], 's1');
      expect(source['citationCount'], 2);
      expect(source, isNot(contains('media')));
    }
    final first = agentSources(atlas, 'A', '', limit: 1);
    expect(first['total'], 2);
    expect(first['nextOffset'], 1);
    final second = agentSources(atlas, 'A', '', offset: first['nextOffset']);
    expect(records(second['sources']).single['citationCount'], 0);
    expect(second['nextOffset'], isNull);
    expect(agentSources(atlas, 'A', 'vytah')['sources'], isEmpty);
  });

  test('Source resolves only the page and the events using its citations', () {
    final before = jsonEncode(atlas.toJson());
    final page = agentSource(atlas, 'A', 's1', limit: 1);
    expect(page['projectId'], 'A');
    expect(page['revision'], 7);
    expect(page['source']['id'], 's1');
    expect(page['total'], 2);
    expect(page['nextOffset'], 1);
    final citation = records(page['citations']).single;
    expect(citation['text'], contains('Františka'));
    final events = records(citation['events']);
    expect(events.map((e) => e['personId']), ['p4', 'p5']);
    expect(events.first['eventId'], atlas.people['p4']!.birth!['id']);
    expect(events.first['type'], 'BIRT');
    expect(records(page['media']).map((m) => m['id']), ['m1', 'm2']);
    expect(records(page['media']).last['caption'], 'Křest');
    final second = agentSource(atlas, 'A', 's1', offset: 1);
    expect(second['nextOffset'], isNull);
    expect(records(second['citations']).single['events'], isEmpty);
    expect(records(second['media']).map((m) => m['id']), ['m1', 'm3']);
    expect(agentSource(atlas, 'A', 's2')['citations'], isEmpty);
    expect(jsonEncode(atlas.toJson()), before);
  });

  test(
    'Findings search includes remarks and file names but omits full notes',
    () {
      for (final term in ['BYDLISTE', 'vytah', 'pending']) {
        final entry = records(agentFindings(atlas, 'A', term)['findings'])
            .single;
        expect(entry['id'], 'j2');
        expect(entry['fileCount'], 1);
        expect(entry['status'], 'pending');
        expect(entry, isNot(contains('remarks')));
        expect(entry, isNot(contains('files')));
      }
      final first = agentFindings(atlas, 'A', '', limit: 1);
      expect(first['total'], 2);
      expect(records(first['findings']).single['id'], 'j2');
      final next = agentFindings(atlas, 'A', '', offset: first['nextOffset']);
      expect(records(next['findings']).single['status'], 'negative');
      expect(agentFindings(atlas, 'A', 'oddanych')['total'], 1);
      expect(agentFindings(atlas, 'A', 'snimek')['findings'], isEmpty);
      expect(agentFindings(atlas, 'A', '', offset: 20)['nextOffset'], isNull);
    },
  );

  test('Unknown source and invalid page bounds fail explicitly', () {
    expect(() => agentSource(atlas, 'A', 'missing'), throwsFormatException);
    expect(
      () => agentSource(atlas, 'A', 's1', limit: 0),
      throwsFormatException,
    );
    expect(
      () => agentSources(atlas, 'A', '', limit: 101),
      throwsFormatException,
    );
    expect(
      () => agentFindings(atlas, 'A', '', offset: -1),
      throwsFormatException,
    );
  });
}
