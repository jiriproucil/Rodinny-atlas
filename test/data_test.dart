import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

void main() {
  late Directory dir;
  late Vault v;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-test-');
    v = Vault(dir);
  });
  tearDown(() {
    v.close();
    dir.deleteSync(recursive: true);
  });
  test('Legacy research subjects survive a rename, deletion, and restart', () {
    final old = Atlas('Test');
    final person = old.people['p'] = Person('p', 'Ada', 'Šedá');
    old.journal.addAll([
      {'id': 'linked', 'person': 'p'},
      {'id': 'manual', 'person': 'p', 'subject': 'Rodiny v Benešově'},
      {'id': 'orphan', 'person': 'old-id'},
    ]);
    final input = old.toJson(), before = jsonEncode(input);
    final snapshot = Atlas.read(input);
    expect(jsonEncode(input), before);
    final expected = [
      {'id': 'linked', 'person': '', 'subject': person.pickerLabel},
      {'id': 'manual', 'person': '', 'subject': 'Rodiny v Benešově'},
      {'id': 'orphan', 'person': '', 'subject': 'old-id'},
    ];
    expect(snapshot.journal, expected);

    final id = v.create(Transfer(old, 'legacy'));
    final loaded = v.open(id);
    loaded.people['p']!.surname = 'Nová';
    v.save(loaded);
    expect(v.open(id).journal, expected);
    loaded.removePerson('p');
    v.save(loaded);
    v.close();
    v = Vault(dir);
    expect(v.open(id).journal, expected);
  });
  test('Restore complete SQLite and PNG in a fresh project after restart', () {
    final t = Transfer(demonstration(false), 'original');
    final png = File('assets/novotni-1908.png').readAsBytesSync();
    t.atlas.title = 'Windows transfer';
    t.atlas.people['p5']!.media.add(t.attach('family-1908.png', png));
    final id = v.create(t);
    v.open(id);
    final backup = v.backup();
    v.close();
    v = Vault(dir);
    final reopened = v.open(id);
    expect(reopened.people.length, 17);
    final restored = v.inspectBackup(backup);
    expect(restored.atlas.toJson(), reopened.toJson());
    final second = v.create(restored);
    expect(second, isNot(id));
    v.open(second);
    expect(v.bytes(restored.atlas.media.single['hash']), png);
    final dest = Platform.environment['ATLAS_QA_BACKUP'];
    if (dest != null) File(dest).writeAsBytesSync(backup);
    final bad = Archive()..addFile(ArchiveFile.string('manifest.json', '{}'));
    expect(
      () => v.inspectBackup(ZipEncoder().encodeBytes(bad)),
      throwsFormatException,
    );
    expect(v.projects().length, 2);
    final z = ZipDecoder().decodeBytes(backup);
    final tampered = Archive()
      ..addFile(
        ArchiveFile.string(
          'manifest.json',
          utf8.decode(z.findFile('manifest.json')!.content),
        ),
      )
      ..addFile(ArchiveFile.bytes('project.sqlite', [1, 2, 3]));
    expect(
      () => v.inspectBackup(ZipEncoder().encodeBytes(tampered)),
      throwsFormatException,
    );
  });
  test('Edits to a restored copy stay local after both vaults reopen', () {
    final otherDir = Directory.systemTemp.createTempSync('atlas-copy-');
    addTearDown(() => otherDir.deleteSync(recursive: true));
    final source = v.create(Transfer(demonstration(false), 'original'));
    final surname = v.open(source).people['p5']!.surname;
    final backup = v.backup();
    final other = Vault(otherDir);
    late final String copy;
    try {
      copy = other.create(other.inspectBackup(backup));
      final edited = other.open(copy);
      edited.people['p5']!.surname = 'Testovací';
      other.save(edited);
    } finally {
      other.close();
    }
    v.close();
    v = Vault(dir);
    final reopened = Vault(otherDir);
    addTearDown(reopened.close);
    expect(reopened.open(copy).people['p5']!.surname, 'Testovací');
    expect(v.open(source).people['p5']!.surname, surname);
    expect(v.inspectBackup(backup).atlas.people['p5']!.surname, surname);
  });
  test(
    'Edits reject stale versions, failed media imports leave no project',
    () {
      final id = v.create(Transfer(Atlas('Project'), 'new'));
      final a = v.open(id), b = v.open(id);
      a.people['1'] = Person('1', 'Žofie', 'Kovářová');
      v.save(a);
      expect(() => v.save(b), throwsStateError);
      expect(v.open(id).search('kovarova'), ['1']);
      final r = Transfer(Atlas('damaged'), 'import');
      r.atlas.media.add({'id': 'm', 'hash': 'absent', 'name': 'x'});
      expect(() => v.create(r), throwsFormatException);
      expect(v.projects().length, 1);
    },
  );
  test('All families, double path, separate group, later connection', () {
    final a = demonstration(false), plan = TreePlan(a, null);
    expect(plan.points.keys.toSet(), a.people.keys.toSet());
    expect(plan.familyLines.length, a.families.length);
    expect(a.route('p0', 'p16'), isEmpty);
    a.families.add(Family('f', ['p9', 'p16']));
    expect(a.route('p0', 'p16'), isNotEmpty);
    expect(a.wouldCycle('p12', 'p0'), isTrue);
    expect(
      a.relatives('p5'),
      containsAll(['p2', 'p3', 'p4', 'p6', 'p7', 'p9']),
    );
  });
  test('Completing one parent family preserves siblings and shared media', () {
    final a = Atlas('siblings');
    for (final id in ['a', 'b', 'c', 'd']) {
      a.people[id] = Person(id, id, '');
    }
    final family = Family('f', ['a'], children: {'c': 'birth', 'd': 'birth'});
    a.families.add(family);
    final pair = a.completeParentsForChild(family, 'b', 'c');
    expect(pair.parents, ['a', 'b']);
    expect(pair.children.keys, ['c']);
    expect(family.children.keys, ['d']);
    final transfer = Transfer(a, 'test'),
        id = transfer.attach('shared.jpg', [1, 2, 3]);
    a.people['c']!.media.add(id);
    a.people['d']!.media.add(id);
    final project = v.create(transfer);
    final data = v.open(project);
    data.removePerson('c');
    v.save(data);
    expect(data.people['d']!.media, [id]);
    data.removePerson('d');
    v.save(data);
    expect(data.media.single['id'], id);
    expect(v.inspectBackup(v.backup()).blobs.values.single, [1, 2, 3]);
    data.deleteMedia(id);
    v.save(data);
    expect(data.media, isEmpty);
    expect(v.inspectBackup(v.backup()).blobs, isEmpty);
  });
  test('Opening a saved tree removes only the redundant path to a parent', () {
    final a = Atlas('Test');
    for (final id in ['a', 'b', 'c', 'half', 'x', 'y']) {
      a.people[id] = Person(id, id, '');
    }
    a.families.addAll([
      Family('single', ['a'], children: {'c': 'birth', 'half': 'birth'}),
      Family('parents', ['b', 'a'], children: {'c': 'birth'}, date: '1997'),
      Family('adoption', ['x', 'y'], children: {'c': 'adopted'}),
    ]);
    final project = v.create(Transfer(a, 'test'));
    final loaded = v.open(project);
    for (final visible in [null, loaded.relatives('c')]) {
      final lines = TreePlan(loaded, visible).familyLines;
      expect(
        lines
            .where((l) => l.family.children.containsKey('c'))
            .map((l) => l.family.id),
        unorderedEquals(['parents', 'adoption']),
      );
    }
    expect(loaded.familyWithParents({'a'})!.children, {'half': 'birth'});
    expect(loaded.familyWithParents({'a', 'b'})!.date, '1997');
    expect(loaded.neighbors(), a.neighbors());
    v.save(loaded);
    expect(v.open(project).toJson(), loaded.toJson());
    expect(v.inspectBackup(v.backup()).atlas.toJson(), loaded.toJson());
  });

  for (final partnersFirst in [true, false]) {
    test(
      'Sequential parent edits share a line (partners first: $partnersFirst)',
      () {
        final a = Atlas('Test');
        for (final id in ['child', 'a', 'b']) {
          a.people[id] = Person(id, id, '');
        }
        final project = v.create(Transfer(a, 'test'));
        final loaded = v.open(project);
        void edit(String id, RelativeRole role, String relative) {
          final draft = PersonRelationships(loaded, id);
          draft.selected[role]!.add(relative);
          final next = draft.buildFamilies();
          loaded.families
            ..clear()
            ..addAll(next);
          v.save(loaded);
        }

        if (partnersFirst) edit('b', RelativeRole.partner, 'a');
        edit('child', RelativeRole.parent, 'a');
        edit('child', RelativeRole.parent, 'b');
        if (!partnersFirst) {
          expect(TreePlan(loaded, null).familyLines, hasLength(2));
          edit('b', RelativeRole.partner, 'a');
        }
        for (final atlas in [loaded, v.open(project)]) {
          final family = TreePlan(atlas, null).familyLines.single.family;
          expect(family.parents.toSet(), {'a', 'b'});
          expect(family.children, {'child': 'birth'});
        }
      },
    );
  }

  test('Only unambiguous shared children are assigned to a couple', () {
    final a = Atlas('Test');
    for (final id in ['a', 'b', 'c', 'one', 'different', 'three']) {
      a.people[id] = Person(id, id, '');
    }
    a.families.addAll([
      Family('ab', ['a', 'b']),
      Family('ac', ['a', 'c']),
      Family(
        'a',
        ['a'],
        children: {'one': 'birth', 'different': 'birth', 'three': 'birth'},
      ),
      Family('b', ['b'], children: {'different': 'foster', 'three': 'birth'}),
      Family('c', ['c'], children: {'three': 'birth'}),
    ]);
    final before = jsonEncode(a.toJson());
    a.reconcileParentLinks();
    expect(jsonEncode(a.toJson()), before);
  });

  test('Completing the only child reuses the recorded partnership', () {
    final a = Atlas('Test');
    final single = Family('single', ['a'], children: {'c': 'adopted'});
    final couple = Family('couple', ['b', 'a'], date: '1995');
    a.families.addAll([single, couple]);
    expect(a.completeParentsForChild(single, 'b', 'c'), same(couple));
    expect(a.families, [couple]);
    expect(couple.children, {'c': 'adopted'});
    expect(couple.date, '1995');
  });
  test(
    'Link a couple and their children together, reusing existing relationships',
    () {
      final a = Atlas('family');
      for (final id in ['a', 'b', 'c', 'd', 'e', 'f']) {
        a.people[id] = Person(id, id, '');
      }
      a.families.addAll([
        Family('couple', ['b', 'a'], date: '1997'),
        Family('one', ['a'], children: {'c': 'adopted', 'e': 'birth'}),
        Family('other', ['b'], children: {'c': 'adopted'}),
        Family('ancestor', ['f'], children: {'a': 'birth'}),
      ]);
      final original = jsonEncode(a.toJson());
      expect(
        () => a.connectFamily({'a', 'b'}, {'d', 'f'}, 'birth'),
        throwsA(isA<FamilyLinkConflict>()),
      );
      expect(jsonEncode(a.toJson()), original);
      a.connectFamily({'a', 'b'}, {'c', 'd'}, 'birth');
      a.connectFamily({'b', 'a'}, {'c', 'd'}, 'birth');
      final id = v.create(Transfer(a, 'test'));
      final saved = v.open(id);
      final pair = saved.familyWithParents({'a', 'b'})!;
      expect(pair.id, 'couple');
      expect(pair.date, '1997');
      expect(pair.children, {'c': 'adopted', 'd': 'birth'});
      expect(saved.familyWithParents({'a'})!.children, {'e': 'birth'});
      expect(saved.familyWithParents({'b'}), isNull);
      expect(saved.route('c', 'd').length, 3);
      expect(saved.route('a', 'd'), ['a', 'd']);
    },
  );
  test('Deleting citations and sources preserves facts and shared attachments after reopening', () {
    final a = demonstration(false);
    final transfer = Transfer(a, 'test');
    final privateScan = transfer.attach('one.png', [1]);
    final png = File('assets/novotni-1908.png').readAsBytesSync();
    final sharedScan = transfer.attach('two.png', png);
    final personPhoto = transfer.attach('three.png', [3]);
    a.sources.add({'id': 's2', 'title': 'Other source'});
    a.citations.first['media'] = [privateScan, sharedScan];
    a.citations.addAll([
      {
        'id': 'c2',
        'source': 's1',
        'media': [personPhoto],
      },
      {
        'id': 'c3',
        'source': 's2',
        'media': [sharedScan],
      },
    ]);
    a.people['p5']!.media.add(personPhoto);
    for (final id in ['p4', 'p5']) {
      a.people[id]!.events.first['citations'] = ['c1', 'c2', 'c3'];
    }
    final project = v.create(transfer);
    final data = v.open(project);
    data.removeCitations({'c1'});
    v.save(data);
    final intermediate = v.open(project);
    expect(intermediate.sources.length, 2);
    expect(intermediate.people['p4']!.events.first['citations'], ['c2', 'c3']);
    expect(intermediate.media.map((m) => m['id']), [
      privateScan,
      sharedScan,
      personPhoto,
    ]);
    intermediate.removeSource('s1');
    v.save(intermediate);
    final result = v.open(project);
    expect(result.sources.single['id'], 's2');
    expect(result.citations.single['id'], 'c3');
    for (final id in ['p4', 'p5']) {
      final fact = result.people[id]!.events.first;
      expect(fact['citations'], ['c3']);
      expect(fact['id'], a.people[id]!.events.first['id']);
    }
    expect(result.people['p5']!.media, [personPhoto]);
    expect(result.citations.single['media'], [sharedScan]);
    final scan = result.media.firstWhere((m) => m['id'] == sharedScan);
    expect(v.bytes(scan['hash']), png);
    expect(result.journal.single, a.journal.single);
    expect(v.inspectBackup(v.backup()).blobs.length, 3);
  });
  for (final version in ['551', '7', 'gdz']) {
    test('Roundtrip $version with event citations and relationships', () {
      final a = demonstration(false);
      final t = Transfer(a, 'demo');
      final mid = t.attach('Česká matrika.png', [4, 5, 6]);
      a.people['p5']!.media.add(mid);
      a.citations.first['media'] = [mid];
      final bytes = writeGed(
        a,
        v7: version != '551',
        bundle: version == 'gdz',
        bytes: (h) => t.blobs[h]!,
      );
      final b = readExchange(bytes, 'tree.${version == "gdz" ? "gdz" : "ged"}');
      expect(b.atlas.people.length, 17);
      expect(b.atlas.families.length, 9);
      expect(
        b.atlas.people.values
            .where((p) => p.name == 'Anežka Králová')
            .single
            .maiden,
        'Králová',
      );
      expect(b.atlas.citations.length, 1);
      if (version == 'gdz') {
        expect(b.blobs.values.single, [4, 5, 6]);
        expect(b.atlas.media.length, 1);
        expect(b.warnings, isEmpty);
      } else {
        expect(b.warnings.keys.any((k) => k.startsWith('FILE')), isTrue);
        final pathKey = b.warnings.keys.singleWhere(
          (k) => k.startsWith('FILE'),
        );
        final fileRef = pathKey.substring('FILE · '.length);
        final withSidecar = readExchange(
          bytes,
          'tree.ged',
          sidecars: {
            decodeGedPath(fileRef): Uint8List.fromList([4, 5, 6]),
          },
        );
        expect(withSidecar.warnings, isEmpty);
        expect(withSidecar.atlas.media.single['name'], 'Česká matrika.png');
      }
    });
  }
  test('GEDCOM edge cases: TITL extension, @ in CONT, NAME suffix, MARR PHRASE, shared NOTE, >2 parents', () {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('media/portret.jpg', [9, 8, 7]))
      ..addFile(
        ArchiveFile.string(
          'gedcom.ged',
          [
            '0 HEAD',
            '1 GEDC',
            '2 VERS 7.0',
            '0 @N1@ SNOTE Sdílená poznámka',
            '1 CONT @@druhý řádek se zavináčem',
            '0 @M1@ OBJE',
            '1 FILE media/portret.jpg',
            '2 FORM image/jpeg',
            '2 TITL Rodinný portrét 1908',
            '0 @I1@ INDI',
            '1 NAME Jan /Novotný/ ml.',
            '1 SEX m',
            '1 OCCU Kovář',
            '2 DATE 1890',
            '1 SNOTE @N1@',
            '1 OBJE @M1@',
            '0 @I2@ INDI',
            '1 NAME Anna /Svobodová/',
            '1 SEX f',
            '0 @I3@ INDI',
            '1 NAME Petr /Novotný/',
            '1 SEX N',
            '0 @I4@ INDI',
            '1 NAME Karel /Novotný/',
            '0 FAM',
            '1 HUSB @I1@',
            '1 WIFE @I2@',
            '1 HUSB @I3@',
            '1 CHIL @I4@',
            '1 MARR',
            '2 DATE',
            '3 PHRASE kolem května 1904',
            '0 FAM',
            '1 HUSB @I2@',
            '1 CHIL @I3@',
            '0 TRLR',
          ].join('\n'),
        ),
      );
    final imported = readExchange(
      ZipEncoder().encodeBytes(archive),
      'rodina.gdz',
    );
    expect(imported.warnings.keys, [
      'FAM/parents > 2 · ${imported.atlas.families.firstWhere((f) => f.dateLabel.isNotEmpty).id}',
    ]);
    final jan = imported.atlas.people['I1']!;
    expect(jan.surname, 'Novotný');
    expect(jan.suffix, 'ml.');
    expect(jan.sex, 'M');
    expect(jan.note, 'Sdílená poznámka\n@druhý řádek se zavináčem');
    expect(jan.events.single['value'], 'Kovář');
    expect(imported.atlas.people['I2']!.sex, 'F');
    expect(imported.atlas.people['I3']!.sex, 'U');
    expect(imported.atlas.people['I4']!.sex, 'U');
    expect(imported.atlas.media.single['name'], 'Rodinný portrét 1908.jpg');
    final marrFamily = imported.atlas.families.firstWhere(
      (f) => f.dateLabel.isNotEmpty,
    );
    expect(marrFamily.datePhrase, 'kolem května 1904');
    expect(imported.atlas.families.every((f) => f.parents.length <= 2), isTrue);

    jan.note = 'První odstavec\n\n@Druhý odstavec';
    final exported7 = writeGed(
      imported.atlas,
      v7: true,
      bytes: (h) => imported.blobs[h]!,
    );
    final gedText7 = utf8.decode(exported7);
    expect(gedText7, contains('2 VERS $appVersion'));
    expect(gedText7, isNot(contains('CONT \n')));
    expect(gedText7, contains('3 PHRASE kolem května 1904'));
    final reimported = readExchange(exported7, 'reimport.ged');
    expect(
      reimported.atlas.people.values.firstWhere((p) => p.given == 'Jan').note,
      'První odstavec\n\n@Druhý odstavec',
    );
    expect(
      reimported.atlas.families
          .firstWhere((f) => f.dateLabel.isNotEmpty)
          .datePhrase,
      'kolem května 1904',
    );

    final extensionless = Atlas('NoExt')
      ..people['p1'] = Person('p1', 'Jan', 'Novák', media: ['m1'])
      ..media.add({'id': 'm1', 'name': 'bezpripony', 'hash': 'h1'});
    final ged551 = utf8.decode(
      writeGed(extensionless, v7: false, bytes: (_) => Uint8List(0)),
    );
    expect(ged551, isNot(contains('2 FORM dat')));
    expect(ged551, contains('1 _FILE media/bezpripony'));
  });
  test('Strom JSON handles missing person references and >2 parents, Vault skips corrupt db and detaches media', () {
    final stromJson = utf8.encode(
      jsonEncode({
        'name': 'Strom test',
        'version': 11,
        'persons': {
          'p1': {'id': 'p1', 'firstName': 'A', 'lastName': 'X'},
          'p2': {'id': 'p2', 'firstName': 'B', 'lastName': 'X'},
          'p3': {'id': 'p3', 'firstName': 'C', 'lastName': 'X'},
          'p4': {
            'id': 'p4',
            'firstName': 'Dítě',
            'lastName': 'X',
            'parentIds': ['p1', 'p2', 'p3', 'ghost'],
          },
        },
        'partnerships': {
          'f1': {
            'id': 'f1',
            'person1Id': 'p1',
            'person2Id': 'ghost2',
            'childIds': ['p4', 'ghost3'],
          },
        },
      }),
    );
    final r = readExchange(Uint8List.fromList(stromJson), 'strom.json');
    expect(r.atlas.families.every((f) => f.parents.length <= 2), isTrue);
    expect(r.atlas.relatives('p4'), containsAll(['p1', 'p2', 'p3']));

    final transfer = Transfer(demonstration(false), 'media-test');
    final mid = transfer.attach('scan.png', [1, 2, 3, 4]);
    transfer.atlas.people['p4']!.media.add(mid);
    transfer.atlas.citations.first['media'] = [mid];
    final pid = v.create(transfer);
    File('${dir.path}/not-a-uuid.atlasdb').writeAsBytesSync([0, 1, 2]);
    File('${dir.path}/${newId()}.atlasdb').writeAsBytesSync([0, 1, 2, 3]);
    expect(v.projects().keys, [pid]);

    final opened = v.open(pid);
    opened.detachPersonMedia('p4', mid);
    v.save(opened);
    expect(opened.media.length, 1);
    opened.detachCitationMedia('c1', mid);
    v.save(opened);
    expect(opened.media.single['id'], mid);
    expect(opened.people['p4']!.media, isEmpty);
    expect(opened.citations.first['media'], isEmpty);
    opened.deleteMedia(mid);
    v.save(opened);
    expect(opened.media, isEmpty);
    expect(v.inspectBackup(v.backup()).blobs, isEmpty);
  });
  for (final size in [1000, 10000]) {
    test('Synthetic project $size open, search, branch and overview', () {
      final a = Atlas('Benchmark');
      for (var i = 0; i < size; i++) {
        a.people['p$i'] = Person('p$i', 'Osoba $i', 'Novák');
        if (i > 0) {
          a.families.add(
            Family('f$i', ['p${(i - 1) ~/ 3}'], children: {'p$i': 'birth'}),
          );
        }
      }
      final id = v.create(Transfer(a, 'benchmark'));
      final watch = Stopwatch()..start();
      final opened = v.open(id);
      final openMs = watch.elapsedMilliseconds;
      watch.reset();
      expect(opened.search('Osoba 887 '), isNotEmpty);
      final searchUs = watch.elapsedMicroseconds;
      watch.reset();
      final focus = TreePlan(opened, opened.relatives('p12'));
      final branchUs = watch.elapsedMicroseconds;
      watch.reset();
      final all = TreePlan(opened, null);
      final wholeMs = watch.elapsedMilliseconds;
      expect(all.points.length, size);
      expect(focus.points.length, greaterThan(1));
      // ignore: avoid_print
      print(
        'BENCH $size: ${File("${dir.path}/$id.atlasdb").lengthSync()} B, open ${openMs}ms, search ${searchUs}us, branch ${branchUs}us, overview ${wholeMs}ms',
      );
    });
  }
}
