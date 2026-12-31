import 'package:family_atlas/model.dart';
import 'package:family_atlas/record_analysis.dart';
import 'package:family_atlas/record_matching.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Czech names and a birth record distinguish namesakes, including a maiden name', () {
    final atlas = Atlas('Test')
      ..people['unknown'] = Person('unknown', 'Anna', 'Říhová')
      ..people['other'] = Person(
        'other',
        'Anna',
        'Říhová',
        sex: 'M',
        events: [event('BIRT', '13 MAR 1880', 'Praha')],
      )
      ..people['best'] = Person(
        'best',
        'Anna Marie',
        'Veselá',
        maiden: 'Říhová',
        events: [event('BIRT', '12 MAR 1880', 'Žďár, Vysočina')],
      );
    final person = ScanPerson(
      'unknown',
      given: ' anna ',
      surname: 'RIHOVA',
      sex: 'F',
      events: [ScanEvent('BIRT', date: '12. 3. 1880', place: 'Zdar')],
    );
    final result = matchRecordPerson(atlas, person, en: false);
    expect(result.map((m) => m.person.id), ['best', 'unknown', 'other']);
    expect(
      result.first.reasons,
      containsAll([
        'Rodné příjmení',
        'Narození · stejné datum',
        'Narození · stejné místo',
      ]),
    );
    expect(result.first.conflicts, isEmpty);
    expect(
      result.last.conflicts,
      containsAll([
        'Narození · jiné datum',
        'Narození · jiné místo',
        'Jiné pohlaví',
      ]),
    );
    expect(person.targetId, isNull);
    expect(person.include, isFalse);
    expect(atlas.people['best']!.surname, 'Veselá');
  });

  test('A surname or address alone is insufficient and twins are not interchangeable', () {
    final atlas = Atlas('Test')
      ..people['a'] = Person(
        'a',
        'Jan',
        'Bílý',
        events: [event('BIRT', '1902-04-03', 'Tábor')],
      )
      ..people['b'] = Person(
        'b',
        'Petr',
        'Bílý',
        events: [event('BIRT', '1902-04-03', 'Tábor')],
      );
    final person = ScanPerson('a', surname: 'Bily');
    List<String> ids() => matchRecordPerson(
      atlas,
      person,
      en: true,
    ).map((m) => m.person.id).toList();
    expect(ids(), isEmpty);
    person.events.add(ScanEvent('BIRT', place: 'Tábor'));
    expect(ids(), isEmpty);
    person.events.single.date = '3. dubna 1902';
    expect(ids(), ['a', 'b']);
    person.events.single.date = 'April 3, 1902';
    expect(ids(), ['a', 'b']);
    person.events.single.date = '3 April 1902';
    expect(ids(), ['a', 'b']);
    person.given = 'Petr';
    expect(ids(), ['b']);
    person.given = person.surname = '';
    expect(ids(), isEmpty);
  });

  test('Ambiguous dates cannot distinguish people by surname alone', () {
    final atlas = Atlas('Test')
      ..people['a'] = Person(
        'a',
        'Jan',
        'Bílý',
        events: [event('BIRT', '1902-04-03', 'Tábor')],
      );
    for (final fact in [
      ScanEvent('BIRT', date: '03/04/1902'),
      ScanEvent('BIRT', date: '04/03/1902'),
      ScanEvent('BIRT', date: '~3. 4. 1902'),
      ScanEvent('BIRT', date: '3. 4. 1902', uncertain: true)..include = true,
    ]) {
      final person = ScanPerson('p', surname: 'Bílý', events: [fact]);
      expect(matchRecordPerson(atlas, person, en: true), isEmpty);
      person.given = 'Jan';
      final candidate = matchRecordPerson(atlas, person, en: true).single;
      expect(candidate.reasons, contains('Birth · same year'));
      expect(candidate.reasons, isNot(contains('Birth · same date')));
      expect(candidate.conflicts, isEmpty);
    }
  });

  test('Excluded and negated facts do not supply a date match', () {
    final atlas = Atlas('Test')
      ..people['n'] = Person(
        'n',
        'Eva',
        'Nová',
        events: [event('DEAT', '1950')..['value'] = 'N'],
      )
      ..people['d'] = Person(
        'd',
        'Eva',
        'Nová',
        events: [event('DEAT', '')..['datePhrase'] = '1950'],
      );
    final death = ScanEvent('DEAT', date: '1950', uncertain: true);
    final scan = ScanPerson('x', given: 'Eva', maiden: 'Nova', events: [death]);
    List<RecordMatch> matches() => matchRecordPerson(atlas, scan, en: true);
    final excluded = matches();
    expect(excluded.first.score, excluded.last.score);
    death.include = true;
    final found = matches();
    expect(found.first.person.id, 'd');
    expect(found.first.reasons, contains('Death · same year'));
    expect(found.last.reasons, isNot(contains('Death · same year')));
    death.date = 'BET 1948 AND 1952';
    expect(matches().first.reasons, isNot(contains('Death · same year')));
  });

  test(
    'Repeated mentions do not combine separate events or inflate a match',
    () {
      final atlas = Atlas('Test')
        ..people['a'] = Person(
          'a',
          'Eva',
          'Nová',
          events: [
            event('BIRT', '1900', 'Praha'),
            event('BIRT', '1910', 'Brno'),
          ],
        );
      final birth = ScanEvent('BIRT', date: '1900', place: 'Brno');
      final scan = ScanPerson(
        'x',
        given: 'Eva',
        surname: 'Nová',
        events: [birth],
      );
      final match = matchRecordPerson(atlas, scan, en: true).single;
      expect(match.reasons, contains('Birth · same year'));
      expect(match.conflicts, contains('Birth · different place'));
      scan.events.add(birth);
      final repeated = matchRecordPerson(atlas, scan, en: true).single;
      expect(repeated.score, match.score);
      expect(repeated.reasons, match.reasons);
    },
  );

  test('A large number of identical names yields a stable shortlist', () {
    final atlas = Atlas('Test');
    for (final id in ['e', 'b', 'f', 'a', 'c', 'd']) {
      atlas.people[id] = Person(id, 'Jiří', 'Dvořák');
    }
    final person = ScanPerson('f', given: 'Jir\u030ci', surname: 'Dvorak');
    final matches = matchRecordPerson(atlas, person, en: true);
    expect(matches.map((m) => m.person.id), ['a', 'b', 'c', 'd']);
    expect(matches.every((m) => m.score >= 0 && m.score <= 100), isTrue);
  });
}
