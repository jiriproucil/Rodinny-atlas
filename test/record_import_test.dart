import 'dart:convert';

import 'package:family_atlas/model.dart';
import 'package:family_atlas/record_analysis.dart';
import 'package:family_atlas/record_import.dart';
import 'package:flutter_test/flutter_test.dart';

const _file = <String, dynamic>{
  'id': 'doc',
  'hash': 'hash',
  'name': 'register.pdf',
};

RecordDraft _preview(
  Atlas atlas,
  List<ScanPerson> people, {
  List<ScanLink> links = const [],
  Json file = _file,
  String? source,
  bool en = true,
}) => prepareRecordImport(
  atlas,
  ScanResult(people, links),
  file: file,
  sourceTitle: 'Register',
  en: en,
  sourceId: source,
);

Atlas _atlas() => Atlas('Test')
  ..people['a'] = Person('a', 'Anna', '')
  ..people['b'] = Person('b', 'Boris', '')
  ..people['c'] = Person('c', 'Cyril', '');

ScanPerson _existing(String id) => ScanPerson(id)
  ..targetId = id
  ..include = true;
ScanLink _link(String a, String b, String kind, [String date = '']) =>
    ScanLink(a, b, kind, date: date)..include = true;

void main() {
  test('Only a complete date in the same year can refine a plain year', () {
    for (final date in [
      '1. 2. 1902',
      '1902-02-01',
      '1 FEB 1902',
      '1 February 1902',
      'February 1, 1902',
      '1. února 1902',
      '1. únor 1902',
      '1. 2. 1903',
      '31. 2. 1902',
      '01/02/1902',
      'asi 1. 2. 1902',
      '1. 2. 1902?',
    ]) {
      final atlas = _atlas();
      atlas.people['a']!.events.add(event('BIRT', '1902'));
      final p = _existing('a');
      p.events.add(ScanEvent('BIRT', date: date));
      final draft = _preview(atlas, [p]);
      final precise = const [
        '1. 2. 1902',
        '1902-02-01',
        '1 FEB 1902',
        '1 February 1902',
        'February 1, 1902',
        '1. února 1902',
        '1. únor 1902',
      ].contains(date);
      expect(draft.atlas.people['a']!.birth!['date'], precise ? date : '1902');
      expect(atlas.people['a']!.birth!['date'], '1902');
      expect(
        draft.changes.join(' '),
        precise
            ? contains('Refines year 1902')
            : isNot(contains('Refines year')),
      );
    }
  });
  test(
    'Equivalent dates add evidence without rewriting or duplicating events',
    () {
      final atlas = _atlas();
      atlas.people['a']!.events.addAll([
        event('BIRT', '1 FEB 1902'),
        event('RESI', '1930-06-07', 'Praha'),
      ]);
      atlas.families.add(Family('f', ['a', 'b'], date: '9 OCT 1929'));
      final p = _existing('a')
        ..events.addAll([
          ScanEvent('BIRT', date: '1. února 1902', place: 'Tábor'),
          ScanEvent('RESI', date: 'June 7, 1930', place: 'Praha'),
        ]);
      final draft = _preview(
        atlas,
        [p, _existing('b')],
        links: [_link('a', 'b', 'spouse', '9. 10. 1929')],
      );
      final saved = draft.atlas.people['a']!;
      expect(saved.events, hasLength(2));
      expect(saved.birthPlace, 'Tábor');
      expect(saved.birth!['date'], '1 FEB 1902');
      expect(saved.events.last['date'], '1930-06-07');
      for (final e in saved.events) {
        expect(e['citations'], [draft.atlas.citations.single['id']]);
      }
      expect(draft.atlas.families.single.date, '9 OCT 1929');
      expect(draft.warnings.single, contains('Already linked'));
    },
  );

  test('Different or ambiguous days never complete a known birth', () {
    for (final date in [
      '2. 2. 1902',
      '01/02/1902',
      'asi 1. 2. 1902',
      '1. 2. 1902?',
    ]) {
      final atlas = _atlas();
      atlas.people['a']!.events.add(event('BIRT', '1 FEB 1902'));
      final p = _existing('a')
        ..events.add(ScanEvent('BIRT', date: date, place: 'Tábor'));
      final draft = _preview(atlas, [p]);
      expect(draft.atlas.people['a']!.birthPlace, isEmpty, reason: date);
      expect(draft.atlas.citations, isEmpty, reason: date);
    }
  });

  test(
    'Only accepted facts enter the draft and the original stays independent',
    () {
      final atlas = _atlas()
        ..revision = 17
        ..projectIdentity = Object();
      atlas.people['a']!.events.add(event('BIRT', '1902'));
      atlas.sources.add({'id': 's', 'title': 'Archive', 'media': <String>[]});
      final before = jsonEncode(atlas.toJson());
      final person =
          ScanPerson(
              'local',
              given: 'Alice',
              surname: 'Nováková',
              sex: 'F',
              events: [
                ScanEvent(
                  'BIRT',
                  date: '1902',
                  place: 'Tábor',
                  page: '7',
                  evidence: 'narozena v Táboře',
                ),
                ScanEvent('RESI', place: 'Ignored', uncertain: true),
                ScanEvent('DEAT', date: '1980')..include = false,
              ],
            )
            ..include = true
            ..targetId = 'a';
      final other = ScanPerson('extra', given: 'Ignored')..targetId = 'b';
      final draft = _preview(
        atlas,
        [person, other],
        links: [_link('local', 'extra', 'parent')],
        source: 's',
      );
      final result = draft.atlas;
      expect(result.revision, 17);
      expect(result.projectIdentity, same(atlas.projectIdentity));
      expect(result.people.length, 3);
      final anna = result.people['a']!;
      expect(anna.name, 'Anna Nováková');
      expect(anna.sex, 'F');
      expect(anna.events.single['place'], 'Tábor');
      expect(anna.events.single['citations'], [result.citations.single['id']]);
      expect(
        result.citations.single,
        containsPair('text', 'narozena v Táboře'),
      );
      expect(result.citations.single['page'], '7');
      expect(result.citations.single['source'], 's');
      expect(result.citations.single['media'], ['doc']);
      expect(result.sources.single['media'], ['doc']);
      expect(result.sources.single['title'], 'Archive');
      expect(anna.media, ['doc']);
      expect(result.people['b']!.media, isEmpty);
      expect(result.families, isEmpty);
      expect(draft.warnings.join(' '), contains('Alice'));
      expect(draft.changes.join(' '), contains('Tábor'));
      expect(draft.changes.join(' '), isNot(contains('Ignored')));
      expect(jsonEncode(atlas.toJson()), before);
    },
  );

  test('Selecting only people or relationships links the file without inventing events', () {
    final a = _existing('a')
      ..includeDetails = false
      ..surname = 'Ignored'
      ..sex = 'F';
    final newPerson = ScanPerson('child', given: 'Dita')..include = true;
    final draft = _preview(
      _atlas(),
      [a, newPerson],
      links: [_link('a', 'child', 'parent')],
    );
    final atlas = draft.atlas;
    final parent = atlas.people['a']!;
    expect(parent.surname, isEmpty);
    expect(parent.sex, 'U');
    final child = atlas.people.values.last;
    expect(child.name, 'Dita');
    expect(parent.media, ['doc']);
    expect(child.media, ['doc']);
    expect(child.events, isEmpty);
    expect(atlas.sources.single['media'], ['doc']);
    expect(atlas.citations, isEmpty);
    expect(atlas.families.single.parents, ['a']);
    expect(atlas.families.single.children, {child.id: 'unknown'});
  });

  test('The same facts, file, citations and links are idempotent on existing profiles', () {
    final people = [_existing('a'), _existing('b')];
    people.first.events.addAll([
      ScanEvent('RESI', date: '1932', place: 'Brno', page: '13'),
      ScanEvent('RESI', date: '1932', place: 'Brno', page: '13'),
      ScanEvent('RESI', date: '1935', place: 'Brno', page: '17'),
    ]);
    final first = _preview(
      _atlas(),
      people,
      links: [_link('a', 'b', 'partner')],
    );
    final again = _preview(
      first.atlas,
      people,
      file: {..._file, 'id': 'new-id'},
      links: [_link('b', 'a', 'partner')],
    );
    expect(again.changes, isEmpty);
    expect(again.warnings, isNotEmpty);
    expect(again.atlas.toJson(), first.atlas.toJson());
    expect(again.atlas.citations, hasLength(2));
    expect(again.atlas.people['a']!.events, hasLength(2));
    expect(again.atlas.media, hasLength(1));
  });

  test(
    'A conflicting date phrase and a negated death stay unchanged and uncited',
    () {
      final atlas = _atlas();
      atlas.people['a']!.events.addAll([
        event('BIRT', '')..['datePhrase'] = 'around 1880',
        event('DEAT', '')..['value'] = 'N',
      ]);
      final a = _existing('a')
        ..events.addAll([
          ScanEvent('BIRT', date: '1900', place: 'Prague'),
          ScanEvent('DEAT', date: '1950'),
          ScanEvent('BAPM', value: 'N'),
          ScanEvent('OCCU'),
        ]);
      final draft = _preview(atlas, [a]);
      expect(draft.warnings, hasLength(4));
      expect(draft.atlas.people['a']!.events, atlas.people['a']!.events);
      expect(draft.atlas.citations, isEmpty);
    },
  );

  test('Details can be declined separately and event provenance can fall back to the person', () {
    final item =
        ScanPerson(
            'id',
            surname: 'Ignored',
            page: '2',
            evidence: 'smith',
            events: [ScanEvent('OCCU', value: 'smith')],
          )
          ..targetId = 'b'
          ..include = true
          ..includeDetails = false;
    final draft = _preview(_atlas(), [item]);
    expect(draft.atlas.people['b']!.surname, isEmpty);
    expect(draft.atlas.people['b']!.events.single['value'], 'smith');
    expect(draft.atlas.citations.single['page'], '2');
    expect(draft.atlas.citations.single['text'], 'smith');
  });

  test('Reject an empty selection, stale target, ambiguous target or changed file without side effects', () {
    final atlas = _atlas()..media.add({..._file});
    final before = jsonEncode(atlas.toJson());
    expect(
      () => _preview(atlas, [ScanPerson('a')], en: false),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('Vyberte'),
        ),
      ),
    );
    expect(
      () => _preview(atlas, [_existing('missing')]),
      throwsFormatException,
    );
    expect(
      () => _preview(atlas, [_existing('a'), _existing('a')]),
      throwsFormatException,
    );
    expect(
      () => _preview(atlas, [_existing('a'), _existing('b')..targetId = 'a']),
      throwsFormatException,
    );
    expect(
      () => _preview(atlas, [_existing('a')], source: 'missing'),
      throwsFormatException,
    );
    expect(
      () => _preview(
        atlas,
        [_existing('a')],
        file: {..._file, 'hash': 'changed'},
      ),
      throwsFormatException,
    );
    expect(jsonEncode(atlas.toJson()), before);
  });

  test('Explicit single parents never imply a couple or assign a child to an existing union', () {
    for (final couple in [true, false]) {
      final atlas = _atlas();
      if (couple) atlas.families.add(Family('f', ['a', 'b']));
      final draft = _preview(
        atlas,
        [_existing('a'), _existing('b'), _existing('c')],
        links: [
          _link('a', 'c', 'parent'),
          _link('b', 'c', 'parent'),
          ScanLink('a', 'b', 'spouse'),
        ],
      );
      draft.atlas.reconcileParentLinks();
      final joint = draft.atlas.familyWithParents({'a', 'b'});
      if (couple) {
        expect(joint!.children, isEmpty);
        expect(joint.hasMarriage, isFalse);
      } else {
        expect(joint, isNull);
      }
      expect(
        draft.atlas.families.where((f) => f.children.containsKey('c')),
        hasLength(2),
      );
    }
  });

  test('A new partnership cannot silently assign an unselected child', () {
    final atlas = _atlas()
      ..families.addAll([
        Family('left', ['a'], children: {'c': 'unknown'}),
        Family('right', ['b'], children: {'c': 'unknown'}),
      ]);
    expect(
      () => _preview(
        atlas,
        [_existing('a'), _existing('b')],
        links: [_link('a', 'b', 'spouse')],
      ),
      throwsFormatException,
    );
    expect(atlas.families, hasLength(2));
  });

  test('Sibling links do not infer parents, ancestry cycles and incompatible roles are blocked', () {
    final people = [_existing('a'), _existing('b'), _existing('c')];
    final sibling = _preview(
      _atlas(),
      people,
      links: [_link('a', 'b', 'sibling'), _link('b', 'a', 'sibling')],
    );
    expect(sibling.atlas.families.single.parents, isEmpty);
    expect(sibling.atlas.siblingsOf('b'), {'a'});
    for (final badLinks in [
      [_link('a', 'a', 'parent')],
      [
        _link('a', 'b', 'parent'),
        _link('b', 'c', 'parent'),
        _link('c', 'a', 'parent'),
      ],
      [
        _link('a', 'c', 'spouse'),
        _link('a', 'b', 'parent'),
        _link('b', 'c', 'parent'),
      ],
      [_link('a', 'b', 'sibling'), _link('a', 'b', 'partner')],
    ]) {
      expect(
        () => _preview(_atlas(), people, links: badLinks),
        throwsFormatException,
      );
    }
  });

  test('An explicit marriage can be undated, dated later and never silently replaced', () {
    final people = [_existing('a'), _existing('b')];
    final first = _preview(
      _atlas(),
      people,
      links: [_link('a', 'b', 'spouse')],
    );
    expect(first.atlas.families.single.hasMarriage, isTrue);
    final dated = _preview(
      first.atlas,
      people,
      links: [_link('a', 'b', 'spouse', '1902')],
    );
    expect(dated.atlas.families.single.date, '1902');
    final changed = _preview(
      dated.atlas,
      people,
      links: [_link('a', 'b', 'spouse', '1911')],
    );
    expect(changed.atlas.families.single.date, '1902');
    expect(changed.changes, isEmpty);
    expect(changed.warnings.single, contains('1911'));
  });
}
