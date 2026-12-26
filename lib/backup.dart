part of 'store.dart';

// The limit is for the compact, uncompressed SQLite snapshot. ZIP headers
// and the manifest are additional, even at exactly 10 GiB.
const backupDatabaseLimit = 10 * 1024 * 1024 * 1024;

class PreparedRestore {
  PreparedRestore._(this.preview, this._stage, this._destination, this._id);

  final Transfer preview;
  final File _stage;
  final File _destination;
  final String _id;

  // Until confirmation only the private staging directory exists. A single
  // same-volume rename makes the fully checked new project visible.
  String commit() {
    if (_destination.existsSync()) throw StaleProjectEdit();
    _stage.renameSync(_destination.path);
    return _id;
  }

  void dispose() {
    if (_stage.parent.existsSync()) _stage.parent.deleteSync(recursive: true);
  }
}

extension BackupFiles on Vault {
  void _checkBackupSize(int size) {
    if (size > maxBackupDatabaseBytes) {
      throw FormatException(
        'Databáze přesahuje limit zálohy / Backup database exceeds the size limit ($maxBackupDatabaseBytes B).',
      );
    }
    if (size <= 0) throw const FormatException('Invalid backup size');
  }

  // The caller owns the returned file until discardBackup, including when
  // the user cancels the destination picker.
  File backupFileSync({int? expectedRevision}) {
    final work = root.createTempSync('.backup-');
    final snapshot = File(path.join(work.path, 'project.sqlite'));
    try {
      active!.execute('VACUUM INTO ?', [snapshot.path]);
      _checkBackupSize(snapshot.lengthSync());
      final project = _inspectSnapshot(
        snapshot,
        expectedRevision: expectedRevision,
      );
      final file = File(
        path.join(
          work.path,
          Platform.isIOS || Platform.isAndroid
              ? _mobileBackupName(project.title)
              : 'project.atlas',
        ),
      );
      _writeArchive(snapshot, file);
      snapshot.deleteSync();
      return file;
    } catch (_) {
      work.deleteSync(recursive: true);
      rethrow;
    }
  }

  void discardBackup(File file) {
    final work = file.parent;
    if (!path.equals(work.parent.path, root.path) ||
        !path.basename(work.path).startsWith('.backup-') ||
        !file.path.endsWith('.atlas')) {
      throw ArgumentError('Expected a temporary backup');
    }
    if (file.existsSync()) file.deleteSync();
    if (work.existsSync()) work.deleteSync();
  }

  Future<PreparedRestore> prepareRestore(File input) {
    final directory = root.path, limit = maxBackupDatabaseBytes;
    final source = input.path;
    return Isolate.run(() {
      final reader = Vault.existing(
        Directory(directory),
        readSettings: false,
        maxBackupDatabaseBytes: limit,
      );
      return reader.prepareRestoreSync(File(source));
    }, debugName: 'Atlas restore');
  }

  PreparedRestore prepareRestoreSync(File input) {
    final work = root.createTempSync('.restore-');
    final snapshot = File(path.join(work.path, 'project.sqlite'));
    final stage = File(path.join(work.path, 'restored.tmp'));
    try {
      _readArchive(input, snapshot);
      // Rebuild using our own schema, just as for other imports. Untrusted
      // tables, triggers and unreferenced media never become a live project.
      final db = sqlite3.open(stage.path);
      final Atlas atlas;
      try {
        Vault._schema(db);
        db.execute('BEGIN');
        atlas = _inspectSnapshot(snapshot, destination: db);
        db.execute('INSERT INTO project VALUES(1,?,0,?)', [
          atlas.title,
          jsonEncode(atlas.toJson()),
        ]);
        db.execute('COMMIT');
      } finally {
        db.close();
      }
      snapshot.deleteSync();
      final id = newId();
      return PreparedRestore._(
        Transfer(atlas, 'Rodinný atlas 1'),
        stage,
        _file(id),
        id,
      );
    } catch (_) {
      work.deleteSync(recursive: true);
      rethrow;
    }
  }

  Atlas _inspectSnapshot(
    File file, {
    Database? destination,
    int? expectedRevision,
  }) {
    final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      if (db.select('PRAGMA quick_check').singleOrNull?.values.first != 'ok') {
        throw const FormatException('SQLite integrity');
      }
      final names = db
          .select("SELECT name FROM sqlite_schema WHERE type='table'")
          .map((r) => r['name'])
          .toSet();
      if (!names.containsAll(['project', 'media'])) {
        throw const FormatException('Backup tables');
      }
      final project = db
          .select('SELECT id, revision, body FROM project LIMIT 2')
          .singleOrNull;
      if (project == null) throw const FormatException('Invalid project count');
      if (expectedRevision != null && project['revision'] != expectedRevision) {
        throw StaleProjectEdit();
      }
      final atlas = _readProject(project)..revision = 0;
      if (destination != null) atlas.validate();
      final seen = <String>{};
      for (final attachment in atlas.allFiles) {
        final hash = attachment['hash'];
        if (hash is String && !seen.add(hash)) continue;
        if (hash is! String ||
            !verifyBackupMedia(db, hash, destination: destination)) {
          final name = safeName(attachment['name']?.toString() ?? '');
          throw FormatException(
            'Chybějící nebo poškozená příloha / Missing or damaged attachment · $name',
          );
        }
      }
      return atlas;
    } finally {
      db.close();
    }
  }

  void _readArchive(File input, File snapshot) {
    final stream = InputFileStream(input.path);
    try {
      // Inspect at most three central headers before decoding anything. In
      // particular, a ZIP name index would hide duplicate entries.
      final directory = ZipDirectory();
      final headers = directory.headers(stream, verify: true).take(3).toList();
      final entries = {for (final h in headers) h.filename: h};
      final db = entries['project.sqlite'], meta = entries['manifest.json'];
      if (headers.length != 2 ||
          directory.totalCentralDirectoryEntries != 2 ||
          db == null ||
          meta == null ||
          meta.uncompressedSize > 8192) {
        throw const FormatException('Invalid backup');
      }
      _checkBackupSize(db.uncompressedSize);
      final manifest = OutputMemoryStream();
      _checkedEntry(meta).decompress(manifest);
      final m = jsonDecode(utf8.decode(manifest.getBytes()));
      if (m is! Json ||
          m['format'] != 'family-atlas' ||
          m['version'] is! int ||
          m['version'] != 1 ||
          m['sha256'] is! String) {
        throw const FormatException('Backup version');
      }
      final output = OutputFileStream(snapshot.path);
      try {
        _checkedEntry(db).decompress(output);
      } finally {
        output.closeSync();
      }
      if (snapshot.lengthSync() != db.uncompressedSize ||
          _snapshotDigest(snapshot) != m['sha256']) {
        throw const FormatException('Backup checksum');
      }
    } on ArchiveException {
      throw const FormatException('Poškozený archiv / Damaged backup archive');
    } finally {
      stream.closeSync();
    }
  }
}

String _mobileBackupName(String title) {
  final name = safeName(title);
  return utf8.encode(name).length <= 240 ? '$name.atlas' : 'Atlas.atlas';
}

ZipFile _checkedEntry(ZipFileHeader header) {
  final type = (header.externalFileAttributes >> 16) & 0xf000;
  final file = header.file;
  if (file == null ||
      (type != 0 && type != 0x8000) ||
      header.externalFileAttributes & 0x10 != 0 ||
      (file.flags | header.generalPurposeBitFlag) & 1 != 0 ||
      file.uncompressedSize != header.uncompressedSize ||
      file.compressedSize != header.compressedSize ||
      file.unsupportedMethod != null ||
      !(header.compressionMethod == 0 &&
              file.compressionMethod == CompressionType.none ||
          header.compressionMethod == 8 &&
              file.compressionMethod == CompressionType.deflate)) {
    throw const FormatException('Invalid backup entry');
  }
  // decompress() caps output at the declared size and checks CRC and length
  // while streaming both old deflated entries and new stored ZIP64 entries.
  return file
    ..verify = true
    ..throwOnError = true;
}

void _writeArchive(File snapshot, File file) {
  final digest = _snapshotDigest(snapshot);
  final input = InputFileStream(snapshot.path);
  try {
    final archive = Archive()
      ..addFile(
        ArchiveFile.stream('project.sqlite', input)
          ..compression = CompressionType.none,
      )
      ..addFile(
        ArchiveFile.string(
          'manifest.json',
          jsonEncode({
            'format': 'family-atlas',
            'version': 1,
            'sha256': digest,
          }),
        ),
      );
    final output = OutputFileStream(file.path);
    try {
      ZipEncoder(streamed: true).encodeStream(archive, output);
    } finally {
      output.closeSync();
    }
    if (archive.first.size > 0xffffffff) finishSingleVolumeZip64(file);
  } finally {
    input.closeSync();
  }
}

String _snapshotDigest(File file) {
  late Digest result;
  final hash = sha256.startChunkedConversion(
    ChunkedConversionSink<Digest>.withCallback((d) => result = d.single),
  );
  final bytes = Uint8List(1024 * 1024);
  final reader = file.openSync();
  try {
    while (true) {
      final count = reader.readIntoSync(bytes);
      if (count == 0) break;
      hash.addSlice(bytes, 0, count, false);
    }
    hash.close();
    return result.toString();
  } finally {
    reader.closeSync();
  }
}
