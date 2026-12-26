import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';
import 'cases/family_records.dart' as records;

void main() {
  records.main();

  test('creation and restore accept the exact same database size', () {
    final dir = Directory.systemTemp.createTempSync('atlas-backup-limit-');
    final base = Vault(dir);
    final id = base.create(Transfer(Atlas('Size boundary'), 'test'));
    base.open(id);
    final original = base.backup();
    final size = ZipDecoder()
        .decodeBytes(original)
        .findFile('project.sqlite')!
        .size;
    base.close();
    addTearDown(() => dir.deleteSync(recursive: true));

    final exact = Vault(dir, maxBackupDatabaseBytes: size);
    try {
      exact.open(id);
      expect(exact.inspectBackup(exact.backup()).atlas.title, 'Size boundary');
    } finally {
      exact.close();
    }
    final smaller = Vault(dir, maxBackupDatabaseBytes: size - 1);
    try {
      smaller.open(id);
      expect(smaller.backup, throwsFormatException);
      expect(() => smaller.inspectBackup(original), throwsFormatException);
      expect(
        dir.listSync().where((f) => f.path.endsWith('.snapshot')),
        isEmpty,
      );
      expect(smaller.open(id).title, 'Size boundary');
    } finally {
      smaller.close();
    }
  });

  test(
    'GEDCOM 5.5.1 preserves multiline Unicode and escaped at signs at wraps',
    () {
      final note = '${'x' * 246}@@🙂\n\n${'ž @🙂' * 160}';
      final a = Atlas('Text')
        ..people['a'] = Person('a', 'Anna', '', note: note);
      final bytes = writeGed(
        a,
        v7: false,
        bytes: (_) => throw StateError('No media'),
      );
      final lines = const LineSplitter().convert(utf8.decode(bytes));
      expect(
        lines.map((l) => l.runes.length + 1),
        everyElement(lessThanOrEqualTo(255)),
      );
      expect(
        readExchange(bytes, 'test.ged').atlas.people.values.single.note,
        note,
      );
    },
  );
}
