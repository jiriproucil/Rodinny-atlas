import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/model.dart';
import 'package:family_atlas/project_roots.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

import 'backup_fixtures.dart';

void main() {
  late Directory dir;
  late Vault vault;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-store-193-');
    vault = Vault(dir);
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });
  String create(String name) => vault.create(Transfer(Atlas(name), 'test'));
  File projectFile(String id) => File(path.join(dir.path, '$id.atlasdb'));
  final stale = throwsA(isA<StaleProjectEdit>());

  test('Deletion requires the originally displayed state, even with the same title', () {
    final active = create('A');
    final target = create('B');
    vault.open(active);
    ProjectListing listing() =>
        vault.listProjects().singleWhere((p) => p.id == target);
    final old = listing();
    final other = Vault.existing(dir);
    try {
      final edited = other.open(target);
      edited.people['p'] = Person('p', 'Ada', 'Test');
      other.save(edited);
    } finally {
      other.close();
    }
    expect(() => vault.deleteProject(target, expected: old), stale);
    expect(projectFile(target).existsSync(), isTrue);
    final fresh = listing();
    expect(fresh.revision, 1);
    vault.deleteProject(target, expected: fresh);
    expect(vault.projects(), {active: 'A'});
  });

  test(
    'A repaired project cannot be deleted with a damaged-file confirmation',
    () {
      final id = newId();
      final file = projectFile(id)..writeAsStringSync('broken');
      final old = vault.listProjects().single;
      expect(old.issue, ProjectIssue.damaged);
      projectFile(create('Recovered')).copySync(file.path);
      expect(() => vault.deleteProject(id, expected: old), stale);
      expect(vault.projects()[id], 'Recovered');
      final broken = newId();
      projectFile(broken).writeAsStringSync('broken');
      final current = vault.listProjects().singleWhere((e) => e.id == broken);
      vault.deleteProject(broken, expected: current);
      expect(projectFile(broken).existsSync(), isFalse);
    },
  );

  test('The active project rejects foreign drafts and detached JSON without ownership', () {
    final first = create('First');
    final second = create('Second');
    final draft = vault.open(first);
    final json = jsonDecode(jsonEncode(draft.toJson()));
    expect(json.containsKey('projectIdentity'), isFalse);
    expect(() => vault.save(Atlas.read(json)), stale);
    vault.open(second);
    expect(() => vault.save(draft), stale);
    expect(vault.open(second).title, 'Second');
    vault.open(first);
    draft.title = 'Updated';
    vault.save(draft);
    expect(vault.open(first).title, 'Updated');
  });

  test('A stale or failed read closes the transaction and reloaded data can be saved', () {
    final id = create('First');
    final before = vault.open(id);
    expect(vault.readAtRevision(0, () => 'Read'), 'Read');
    expect(
      () => vault.readAtRevision<void>(0, () => throw FormatException('Test')),
      throwsFormatException,
    );
    final other = Vault.existing(dir);
    try {
      final edit = other.open(id)..title = 'Second';
      other.save(edit);
      expect(() => vault.checkRevision(before.revision), stale);
      var called = false;
      expect(() => vault.readAtRevision(0, () => called = true), stale);
      expect(called, isFalse);
      final reloaded = vault.reloadIfChanged(before.revision)!;
      expect(reloaded.title, 'Second');
      vault.save(reloaded..title = 'Third');
      expect(other.reloadIfChanged(edit.revision)!.title, 'Third');
    } finally {
      other.close();
    }
  });

  test(
    'Bad media is blocked on read and a verified upload repairs it atomically',
    () {
      final transfer = Transfer(Atlas('Test'), 'test')
        ..attach('scan.pdf', [1, 2, 3]);
      final id = vault.create(transfer);
      final a = vault.open(id);
      final hash = transfer.blobs.keys.single;
      final bad = Uint8List.fromList([1, 2, 4]);
      vault.active!.execute('UPDATE media SET data=?', [bad]);
      final damaged = throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('scan.pdf'),
        ),
      );
      expect(() => vault.bytes(hash), damaged);
      expect(() => vault.save(a, {hash: bad}), throwsFormatException);
      expect(vault.open(id).revision, 0);
      vault.save(a, transfer.blobs);
      expect(vault.bytes(hash), [1, 2, 3]);
      expect(vault.inspectBackup(vault.backup()).blobs[hash], [1, 2, 3]);
      vault.active!.execute('DELETE FROM media');
      expect(() => vault.bytes(hash), damaged);
      vault.save(a, transfer.blobs);
      expect(vault.bytes(hash), [1, 2, 3]);
    },
  );

  test('An attempted repair with a stale revision is rolled back', () {
    final transfer = Transfer(Atlas('Test'), 'test')..attach('scan.pdf', [1]);
    final id = vault.create(transfer);
    final staleDraft = vault.open(id);
    vault.save(vault.open(id));
    vault.active!.execute('UPDATE media SET data=?', [
      Uint8List.fromList([2]),
    ]);
    expect(() => vault.save(staleDraft, transfer.blobs), stale);
    expect(
      () => vault.bytes(transfer.blobs.keys.single),
      throwsFormatException,
    );
    expect(vault.open(id).revision, 1);
  });

  test(
    'Read-only discovery and open do not create preferences or lock files',
    () {
      final id = create('Copied project');
      final folder = Directory(path.join(dir.path, 'copied'))..createSync();
      projectFile(id).copySync(path.join(folder.path, '$id.atlasdb'));
      final reader = Vault.existing(folder);
      try {
        expect(reader.pref('last'), isNull);
        expect(reader.projects(), {id: 'Copied project'});
        expect(reader.open(id, readOnly: true).title, 'Copied project');
      } finally {
        reader.close();
      }
      expect(folder.listSync().map((f) => path.basename(f.path)), [
        '$id.atlasdb',
      ]);
    },
  );

  test('Root and vault discovery use the same filename rules', () {
    final modern = windowsProjectRoots(dir.path).single
      ..createSync(recursive: true);
    final legacy = Directory(
      path.join(dir.path, 'cz.rodinnyatlas', 'Family Atlas', 'Atlas'),
    )..createSync(recursive: true);
    final id = create('Test');
    projectFile(id).copySync(path.join(modern.path, 'copy.atlasdb'));
    projectFile(id).copySync(path.join(legacy.path, '$id.atlasdb'));
    expect(windowsProjectRoots(dir.path).single.path, legacy.path);
    final upper = File(path.join(modern.path, '$id.ATLASDB'));
    projectFile(id).copySync(upper.path);
    final reader = Vault.existing(modern);
    try {
      expect(reader.hasProjectFiles, Platform.isWindows);
      expect(reader.listProjects().length, Platform.isWindows ? 1 : 0);
      expect(windowsProjectRoots(dir.path).length, Platform.isWindows ? 2 : 1);
    } finally {
      reader.close();
    }
  });
}
