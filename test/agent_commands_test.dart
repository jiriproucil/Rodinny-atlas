import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/agent_commands.dart';
import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Directory root;
  late Vault vault;
  late String project, birth, entry;

  setUp(() {
    root = Directory.systemTemp.createTempSync('atlas-commands-');
    final atlas = demonstration(false);
    for (var i = 0; i < 105; i++) {
      atlas.people['t$i'] = Person('t$i', 'Jan', 'Testovací');
    }
    birth = atlas.people['p4']!.birth!['id'];
    entry = atlas.journal.single['id'];
    final setup = Vault(root);
    project = setup.create(Transfer(atlas, 'test'));
    setup.setPref('last', 'unchanged');
    setup.close();
    vault = Vault.existing(root);
  });
  tearDown(() {
    vault.close();
    root.deleteSync(recursive: true);
  });

  Json execute(List<String> args) =>
      runAgentQuery(vault, positionalQuery(args), positional: true);
  Json card() => execute(['person', project, 'p4']);
  void expectReadOnly() {
    expect(
      () => vault.active!.execute('UPDATE project SET revision=revision'),
      throwsA(
        isA<SqliteException>().having(
          (e) => e.resultCode,
          'SQLITE_READONLY',
          8,
        ),
      ),
    );
  }

  Json batch(List<Json> changes) => {
    'projectId': project,
    'revision': 0,
    'changes': changes,
  };
  Json change() => {
    'personId': 'p4',
    'event': {'id': birth, 'type': 'BIRT', 'place': 'Tábor'},
    'citation': {
      'source': {'title': 'Matrika II'},
      'page': '19',
    },
  };
  const finding = {
    'personId': 'p5',
    'finding': {'title': 'Rozpor', 'note': 'Zkontrolovat ještě jednou.'},
  };

  final exe = File('release/$appVersion/Windows/agent/bin/atlas.exe');
  test(
    'Bundled CLI reads UTF-8 once and separates queries from writes',
    () async {
      Future<Json> invoke(String command, Json input, {String? error}) async {
        final process = await Process.start(
          exe.absolute.path,
          ['--root', root.path, command, '-'],
          environment: {'APPDATA': root.path},
        );
        final output = process.stdout.transform(utf8.decoder).join();
        final errors = process.stderr.transform(utf8.decoder).join();
        process.stdin.add(utf8.encode(jsonEncode(input)));
        await process.stdin.close();
        final code = await process.exitCode;
        final out = await output, err = await errors;
        if (error == null) {
          expect(code, 0, reason: err);
          expect(err, isEmpty);
          if (command == 'query') {
            expect(const LineSplitter().convert(out), hasLength(1));
          }
          return jsonDecode(out);
        }
        expect(code, isNonZero);
        expect(out, isEmpty);
        final result = jsonDecode(err);
        expect(result['code'], error);
        return result;
      }

      final list = await invoke('query', {'command': 'projects'});
      expect(list['projects'].single['id'], project);
      final matches = await invoke('query', {
        'command': 'search',
        'projectId': project,
        'query': 'Novotný František 1877',
      });
      expect(matches['people'].single['name'], 'František Novotný');
      final proposal = batch([change(), finding]);
      await invoke('query', {
        'command': 'apply',
        ...proposal,
      }, error: 'invalid_input');
      final invalid = await invoke(
        'apply',
        batch([
          change(),
          {...finding, 'personId': 'missing'},
        ]),
        error: 'invalid_change',
      );
      expect(invalid['changeIndex'], 1);
      final preview = await invoke('preview', proposal);
      expect(preview['status'], 'preview');
      expect(card()['revision'], 0);
      final saved = await invoke('apply', proposal);
      expect(saved['revision'], 1);
      await invoke('apply', proposal, error: 'stale_revision');
      final person = await invoke('query', {
        'command': 'person',
        'projectId': project,
        'personId': 'p4',
      });
      expect(person['person']['events'][0]['place'], 'Tábor');
      final verified = await invoke('query', {
        'command': 'finding',
        'projectId': project,
        'entryId': saved['changes'][1]['finding']['id'],
      });
      expect(verified['finding']['title'], 'Rozpor');
      expect(verified['revision'], 1);
    },
    skip: !Platform.isWindows || !exe.existsSync(),
  );

  test(
    'Discovery covers both command forms and reads leave settings alone',
    () {
      final commands = [
        ['projects'],
        ['overview', project],
        ['search', project, 'Novotny 1877', '--limit', '1'],
        ['person', project, 'p4'],
        ['ancestors', project, 'p9', '--depth', '2', '--limit', '3'],
        ['descendants', project, 'p4', '--offset', '1'],
        ['route', project, 'p4', 'p9'],
        ['sources', project, 'matrika'],
        ['source', project, 's1'],
        ['findings', project],
        ['finding', project, entry],
      ];
      final description = agentDescription();
      expect(
        description['commands'].keys,
        unorderedEquals(commands.map((c) => c.first)),
      );
      expect(description['version'], appVersion);
      expect(description['author'], appAuthor);
      for (final args in commands) {
        final request = jsonDecode(jsonEncode(positionalQuery(args)));
        expect(
          runAgentQuery(vault, request),
          execute(args),
          reason: args.first,
        );
      }
      expect(execute(['projects'])['lastProjectId'], 'unchanged');
      expect(card()['revision'], 0);
      expectReadOnly();
    },
  );

  test('Query pages results, legacy search returns all namesakes', () {
    final request = positionalQuery(['search', project, 'testovaci']);
    expect(execute(['search', project, 'testovaci'])['people'], hasLength(105));
    final page = runAgentQuery(vault, request);
    expect(page['people'], hasLength(20));
    expect(page['nextOffset'], 20);
    expect(page['total'], 105);
    expect(
      runAgentQuery(vault, {...request, 'offset': 100})['people'],
      hasLength(5),
    );
  });

  test('Untrusted query input cannot select paths, write, or ignore invalid fields', () {
    final request = {'command': 'search', 'projectId': project};
    for (final input in [
      [],
      null,
      'projects',
      {'command': 'apply', ...finding},
      {'command': 'preview'},
      {'command': 'query'},
      {'command': 'delete'},
      {'command': 'projects', 'root': '..'},
      {'command': 'person'},
      {...request, 'revision': 0},
      {...request, 'query': null},
      {...request, 'projectId': '../outside'},
      {...request, 'depth': 3},
      {...request, 'limit': '1'},
      {...request, 'limit': 101},
      {...request, 'offset': -1},
      {...request, 'offset': 3.5},
    ]) {
      expect(
        () => runAgentQuery(vault, input),
        throwsFormatException,
        reason: '$input',
      );
    }
    for (final invalid in [
      ['person', project],
      ['projects', 'extra'],
      ['search', project, '--limit', '1', '--limit', '2'],
      ['ancestors', project, 'p4', '--depth', '11'],
      ['source', project, 's1', '--offset'],
    ]) {
      expect(() => execute(invalid), throwsFormatException);
    }
    expect(card()['revision'], 0);
  });

  test('Changes share one revision, keep step-by-step previews and verify on reload', () {
    final input = batch([
      change(),
      {
        'personId': 'p4',
        'event': {'id': birth, 'type': 'BIRT', 'date': '12 MAR 1877'},
        'citation': {'id': 'c1'},
      },
      finding,
    ]);
    final preview = runAgentProposal(vault, input, apply: false);
    expect(preview['status'], 'preview');
    expect(preview['changes'][0]['event']['date'], '1877');
    expect(preview['changes'][1]['before']['place'], 'Tábor');
    expect(preview['changes'][1]['event']['date'], '12 MAR 1877');
    expectReadOnly();
    expect(card()['revision'], 0);
    expect(execute(['sources', project])['total'], 1);
    final saved = runAgentProposal(vault, input, apply: true);
    expect(saved['status'], 'saved');
    expect(saved['revision'], 1);
    final id = saved['changes'][2]['finding']['id'] as String;
    expect(execute(['finding', project, id])['finding']['status'], 'pending');
    expect(card()['person']['events'][0]['place'], 'Tábor');
    expect(card()['person']['events'][0]['date'], '12 MAR 1877');
    expect(card()['citations'], hasLength(2));
    expect(
      () => runAgentProposal(vault, input, apply: true),
      throwsA(isA<StaleProposal>()),
    );
    expect(card()['revision'], 1);
  });

  test(
    'Invalid late item discards earlier facts, citations and journal entries',
    () {
      final original = card();
      for (final invalid in [
        {...change(), 'personId': 'unknown'},
        {...finding, 'revision': 0},
        {...finding, 'projectId': project},
        {...finding, 'extra': true},
        {
          ...change(),
          'event': {'id': birth, 'type': 'BIRT', 'place': 'Písek'},
        },
      ]) {
        final input = batch([change(), finding, invalid]);
        expect(
          () => runAgentProposal(vault, input, apply: true),
          throwsA(isA<InvalidAgentChange>().having((e) => e.index, 'index', 2)),
        );
        expect(card(), original);
        expect(execute(['findings', project])['total'], 1);
        expect(execute(['sources', project])['total'], 1);
      }
    },
  );

  test('Single proposals remain strict, batch limits and envelope cannot be bypassed', () {
    final single = {'projectId': project, 'revision': 0, ...change()};
    for (final invalid in [
      {...single, 'unknown': 1},
      batch([]),
      batch(List<Json>.filled(maxAgentChanges + 1, finding)),
      {
        ...batch([finding]),
        ...single,
      },
    ]) {
      expect(
        () => runAgentProposal(vault, invalid, apply: true),
        throwsFormatException,
      );
    }
    expect(
      () => parseProposal(jsonEncode(batch([finding]))),
      throwsFormatException,
    );
    expect(
      runAgentProposal(vault, single, apply: true)['event']['place'],
      'Tábor',
    );
    expect(card()['revision'], 1);
  });

  test('Imported IDs are never silently trimmed to select another record', () {
    final atlas = demonstration(false);
    final other = Person(' p4', 'Cyril', 'Test');
    atlas.people[other.id] = other;
    for (final id in ['e1', ' e1']) {
      other.events.add({...event('RESI', '1890'), 'id': id});
    }
    atlas.sources.add({'id': ' s1', 'title': 'Jiný pramen'});
    atlas.citations.add({'id': ' c1', 'source': ' s1', 'page': '20'});
    final change = {
      'projectId': 'A',
      'revision': 0,
      'personId': ' p4',
      'event': {'id': ' e1', 'type': 'RESI', 'place': 'Tábor'},
      'citation': {'id': ' c1'},
    };
    final result = prepareProposal(atlas, 'A', change);
    expect(result['personName'], other.name);
    expect(other.events.first['place'], '');
    expect(other.events.last['citations'], [' c1']);
    expect(result['source']['id'], ' s1');
    final next = prepareProposal(atlas, 'A', {
      ...change,
      'citation': {
        'source': {'id': ' s1'},
        'page': '21',
      },
    });
    expect(next['citation']['source'], ' s1');
    atlas.validate();
    expect(
      () => prepareProposal(atlas, 'A', {...change, 'revision': '0'}),
      throwsA(allOf(isA<FormatException>(), isNot(isA<StaleProposal>()))),
    );
  });
}
