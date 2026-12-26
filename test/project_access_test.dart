import 'dart:io';

import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/project_roots.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

import 'cases/proposals_and_tree.dart' as agent_tree;
import 'cases/exchange_integrity.dart' as exchange;
import 'cases/household_links.dart' as family;
import 'cases/project_storage.dart' as store;

void main() {
  group('Proposals, translation and tree', agent_tree.main);
  group('Family and search', family.main);
  group('Storage and research', store.main);
  group('Exchange', exchange.main);

  test('Windows finds projects under all Windows publisher names', () {
    final dir = Directory.systemTemp.createTempSync('atlas-root-');
    addTearDown(() => dir.deleteSync(recursive: true));
    List<String> choices() =>
        windowsProjectRoots(dir.path).map((d) => d.absolute.path).toList();
    final modern = Directory(choices().single)..createSync(recursive: true);
    expect(
      modern.path,
      path.join(dir.path, 'jiriproucil', 'Family Atlas', 'Atlas'),
    );
    final previous = Directory(
      path.join(dir.path, 'jiriprouciltest', 'Family Atlas', 'Atlas'),
    )..createSync(recursive: true);
    final legacy = Directory(
      path.join(dir.path, 'cz.rodinnyatlas', 'Family Atlas', 'Atlas'),
    )..createSync(recursive: true);
    File.fromUri(previous.uri.resolve('settings.db')).createSync();
    expect(choices(), [previous.path]);
    File.fromUri(
      legacy.uri.resolve('11111111-2222-3333-4444-555555555555.atlasdb'),
    ).createSync();
    expect(choices(), [legacy.path]);
    File.fromUri(
      previous.uri.resolve('00000000-2222-3333-4444-555555555555.atlasdb'),
    ).createSync();
    expect(choices(), [previous.path, legacy.path]);
    File.fromUri(
      modern.uri.resolve('99999999-2222-3333-4444-555555555555.atlasdb'),
    ).createSync();
    expect(choices(), [modern.path, previous.path, legacy.path]);
    expect(() => windowsProjectRoots(''), throwsA(isA<FileSystemException>()));
  });

  test('Discovery skips unrelated publishers, backups and nested copies', () {
    final dir = Directory.systemTemp.createTempSync('atlas-scope-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final preferred = windowsProjectRoots(dir.path).single.path;
    for (final folder in [
      'different',
      'jiriproucil-backup',
      path.join('backup', 'jiriprouciltest'),
    ]) {
      final root = Directory(
        path.join(dir.path, folder, 'Family Atlas', 'Atlas'),
      )..createSync(recursive: true);
      File.fromUri(
        root.uri.resolve('00000000-2222-3333-4444-555555555555.atlasdb'),
      ).createSync();
    }
    expect(windowsProjectRoots(dir.path).single.path, preferred);
  });

  test('A junction and its destination expose one project folder', () {
    final dir = Directory.systemTemp.createTempSync('atlas-alias-');
    final legacy = Directory(
      path.join(dir.path, 'cz.rodinnyatlas', 'Family Atlas', 'Atlas'),
    );
    final alias = Link(windowsProjectRoots(dir.path).single.path);
    addTearDown(() {
      if (alias.existsSync()) alias.deleteSync();
      dir.deleteSync(recursive: true);
    });
    final v = Vault(legacy);
    try {
      v.create(Transfer(Atlas('Temporary'), 'test'));
    } finally {
      v.close();
    }
    if (Platform.isWindows) {
      // Real installations can have a directory junction without the
      // Developer Mode privilege required to create a symbolic link.
      alias.parent.createSync(recursive: true);
      final result = Process.runSync(
        'powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'New-Item -ItemType Junction -Path $env:ATLAS_ALIAS -Target $env:ATLAS_TARGET -ErrorAction Stop',
        ],
        environment: {'ATLAS_ALIAS': alias.path, 'ATLAS_TARGET': legacy.path},
      );
      expect(result.exitCode, 0, reason: result.stderr.toString());
    } else {
      alias.createSync(legacy.path, recursive: true);
    }
    expect(windowsProjectRoots(dir.path), hasLength(1));
  });

  test('A date phrase permits the same full date but no contradictory day', () {
    final a = demonstration(false);
    final birth = a.people['p4']!.birth!
      ..['date'] = ''
      ..['datePhrase'] = '12. 3. 1877';
    void submit(String date) {
      prepareProposal(a, 'A', {
        'projectId': 'A',
        'personId': 'p4',
        'revision': a.revision,
        'event': {'id': birth['id'], 'type': 'BIRT', 'date': date},
        'citation': {'id': 'c1'},
      });
    }

    for (final date in ['1877', '13 MAR 1877', '1877-02-29', '1877-03']) {
      expect(() => submit(date), throwsFormatException);
      expect(birth['date'], isEmpty);
    }
    submit('12 MAR 1877');
    expect(birth['date'], '12 MAR 1877');
    expect(birth['datePhrase'], '12. 3. 1877');
  });
}
