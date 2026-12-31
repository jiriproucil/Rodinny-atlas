import 'dart:convert';
import 'dart:typed_data';

import 'package:family_atlas/record_analysis.dart';
import 'package:family_atlas/record_extraction.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Document type is identified by its complete magic signature', () {
    String? mime(List<int> bytes) => recordMimeType(Uint8List.fromList(bytes));
    expect(maxRecordBytes, 14 * 1024 * 1024);
    expect(mime('%PDF-1.7'.codeUnits), 'application/pdf');
    expect(mime([0xff, 0xd8, 0xff, 0xe0]), 'image/jpeg');
    expect(mime([0x89, ...'PNG'.codeUnits, 13, 10, 26, 10]), 'image/png');
    expect(mime('RIFF1234WEBPVP8 '.codeUnits), 'image/webp');
    expect(mime([]), isNull);
    expect(mime('%PDF'.codeUnits), isNull);
    expect(mime([0xff, 0xd8]), isNull);
    expect(mime([0x89, ...'PNG'.codeUnits, 13, 10]), isNull);
    expect(mime('RIFF1234WAVE'.codeUnits), isNull);
    expect(mime('file1234WEBP'.codeUnits), isNull);
    expect(mime('filename.jpeg'.codeUnits), isNull);
  });

  test(
    'Both prompts contain the same parseable shape and explain local IDs',
    () {
      for (final en in [false, true]) {
        final prompt = recordPrompt(en);
        expect(prompt, contains(en ? 'witnesses' : 'svědků'));
        expect(prompt, contains(en ? 'Ignore' : 'Ignoruj'));
        for (final code in {...scanEventTypes, ...scanLinkTypes}) {
          expect(prompt, contains(code));
        }
        final sample = parseRecord(prompt.substring(prompt.indexOf('{')), en);
        expect(sample.people.first.events.single.type, 'BIRT');
        expect(sample.links.single.from, sample.people.last.id);
        expect(sample.links.single.to, sample.people.first.id);
      }
    },
  );

  test(
    'Evidence, uncertain events and marriage dates survive a fenced reply',
    () {
      final json = jsonEncode({
        'people': [
          {
            'id': 'a',
            'given': ' Anna ',
            'surname': 'Černá',
            'maiden': 'Novotná',
            'sex': 'F',
            'role': 'matka',
            'page': '2',
            'evidence': 'Anna, roz. Novotná',
            'events': [
              {
                'type': 'RESI',
                'date': 'asi 1870',
                'place': 'Tábor',
                'page': '2',
                'evidence': 'bytem Tábor?',
                'uncertain': true,
              },
              {
                'type': 'OCCU',
                'value': 'švadlena',
                'detail': 'mistrová',
                'evidence': 'švadlena',
              },
            ],
          },
          {'id': 'b', 'given': 'Jan'},
          {'id': 'c', 'given': 'Josef'},
          {'id': 'd', 'role': 'svědek', 'evidence': 'svědek [nečitelné]'},
          {'id': 'e', 'surname': 'Novák'},
        ],
        'links': [
          {
            'from': 'a',
            'to': 'b',
            'kind': 'spouse',
            'date': '3 MAY 1869',
            'page': '2',
            'evidence': 'oddáni 3. května 1869',
          },
          {'from': 'a', 'to': 'c', 'kind': 'parent', 'uncertain': true},
          {'from': 'c', 'to': 'e', 'kind': 'sibling'},
          {'from': 'd', 'to': 'e', 'kind': 'partner'},
        ],
        'warning': 'Část dokladu je poškozená.',
      });
      final result = parseRecord('```json\r\n$json\r\n```', false);
      final mother = result.people.first;
      expect(mother.name, 'Anna Černá');
      expect(mother.maiden, 'Novotná');
      expect(mother.sex, 'F');
      expect(mother.role, 'matka');
      expect(mother.page, '2');
      expect(mother.evidence, 'Anna, roz. Novotná');
      expect(mother.events.first.date, 'asi 1870');
      expect(mother.events.first.place, 'Tábor');
      expect(mother.events.first.page, '2');
      expect(mother.events.first.evidence, 'bytem Tábor?');
      expect(mother.events.first.uncertain, isTrue);
      expect(mother.events.first.include, isFalse);
      expect(mother.events.last.detail, 'mistrová');
      expect(mother.events.last.value, 'švadlena');
      expect(result.people[3].uncertain, isTrue);
      expect(result.people.last.sex, 'U');
      expect(
        result.people.every((p) => !p.include && p.targetId == null),
        isTrue,
      );
      expect(result.links.every((link) => !link.include), isTrue);
      expect(result.links.first.date, '3 MAY 1869');
      expect(result.links.first.page, '2');
      expect(result.links.first.evidence, 'oddáni 3. května 1869');
      expect(result.links[1].uncertain, isTrue);
      expect(result.links.map((link) => link.kind).toSet(), scanLinkTypes);
      expect(result.warning, 'Část dokladu je poškozená.');
    },
  );

  test('An unreadable record does not need invented people', () {
    final result = parseRecord(
      '{"people":[],"links":[],"warning":"Unreadable"}',
      true,
    );
    expect(result.people, isEmpty);
    expect(result.links, isEmpty);
    expect(result.warning, 'Unreadable');
  });

  const a = {'id': 'a', 'given': 'Anna'};
  const b = {'id': 'b', 'given': 'Jan'};
  const birth = {'type': 'BIRT', 'date': '1870'};
  const parent = {'from': 'a', 'to': 'b', 'kind': 'parent'};

  test('Only local review may select, merge, or include changes', () {
    for (final extra in [
      {'include': true},
      {'includeDetails': false},
      {'targetId': 'existing'},
      {'personId': 'person'},
      {'projectId': 'tree'},
      {'revision': 12},
    ]) {
      for (final reply in [
        {
          'people': [a, b],
          'links': [parent],
          ...extra,
        },
        {
          'people': [
            {...a, ...extra},
          ],
          'links': [],
        },
        {
          'people': [
            {
              ...a,
              'events': [
                {...birth, ...extra},
              ],
            },
          ],
          'links': [],
        },
        {
          'people': [a, b],
          'links': [
            {...parent, ...extra},
          ],
        },
      ]) {
        expect(
          () => parseRecord(jsonEncode(reply), true),
          throwsFormatException,
        );
      }
    }
  });

  test('Refuse incomplete records and unsafe or inconsistent references', () {
    for (final reply in [
      null,
      [],
      {},
      {
        'people': [a],
      },
      {'links': []},
      {'people': {}, 'links': []},
      {
        'people': [a],
        'links': null,
      },
      {
        'people': [a],
        'links': [],
        'warning': 42,
      },
      for (final person in [
        null,
        a,
        {'id': 'b'},
        {...b, 'id': ' b'},
        {...b, 'id': 2},
        {...b, 'sex': 'unknown'},
        {...b, 'surname': null},
        {...b, 'uncertain': 'false'},
        {...b, 'events': false},
        for (final event in [
          null,
          {'type': 'DEAT'},
          {...birth, 'type': 'DELETE'},
          {...birth, 'date': 1870},
        ])
          {
            ...b,
            'events': [event],
          },
      ])
        {
          'people': [a, person],
          'links': [],
        },
      for (final link in [
        null,
        parent,
        {...parent, 'from': 'b'},
        {...parent, 'from': 'c'},
        {...parent, 'to': 'c'},
        {...parent, 'to': 'b '},
        {...parent, 'kind': 'witness'},
        {...parent, 'date': '1870'},
      ])
        {
          'people': [a, b],
          'links': [parent, link],
        },
    ]) {
      expect(
        () => parseRecord(jsonEncode(reply), false),
        throwsFormatException,
      );
    }
  });

  test('Failures are localized and never echo private text or recover partial JSON', () {
    const valid = '{"people":[{"id":"a","given":"PRIVATE"}],"links":[]}';
    for (final input in [
      '',
      '$valid $valid',
      'Explanation: $valid',
      '```json\n$valid',
      valid.substring(0, valid.length - 1),
      '{"people":[],"links":[],"PRIVATE":true}',
    ]) {
      String message(bool en) {
        try {
          parseRecord(input, en);
          fail('Expected a rejected reply');
        } on FormatException catch (error) {
          expect(error.toString(), isNot(contains('PRIVATE')));
          expect(error.source, isNull);
          return error.message;
        }
      }

      expect(message(true), isNot(message(false)));
    }
  });
}
