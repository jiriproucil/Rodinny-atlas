import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart';

import 'model.dart';
import 'project_roots.dart';

class Transfer {
  Transfer(this.atlas, this.format);
  final Atlas atlas;
  final String format;
  final blobs = <String, Uint8List>{};
  final warnings = <String, int>{};
  void warn(String s) {
    warnings.update(s, (v) => v + 1, ifAbsent: () => 1);
  }

  String attach(String name, List<int> bytes) {
    final id = newId(), hash = sha256.convert(bytes).toString();
    atlas.media.add({'id': id, 'name': safeName(name), 'hash': hash});
    blobs[hash] = Uint8List.fromList(bytes);
    return id;
  }
}

String safeName(String s) {
  final base = s
      .replaceAll('\\', '/')
      .split('/')
      .last
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_')
      .trim();
  return base.isEmpty || base == '.' || base == '..' ? 'attachment' : base;
}

class StaleProjectEdit extends StateError {
  StaleProjectEdit()
    : super(
        'Concurrent edit. Read the updated project and compare your change.',
      );
}

enum ProjectIssue { damaged, busy, unsupported, inaccessible }

typedef ProjectListing = ({
  String id,
  String title,
  ProjectIssue? issue,
  int? revision,
  DateTime modified,
  int size,
});

class Vault {
  Vault(this.root, {this.maxBackupDatabaseBytes = 1024 * 1024 * 1024})
    : _canRemember = true {
    root.createSync(recursive: true);
    _openSettings(path.join(root.path, 'settings.db'));
  }
  Vault.existing(
    this.root, {
    bool readSettings = true,
    this.maxBackupDatabaseBytes = 1024 * 1024 * 1024,
  }) : _canRemember = false {
    if (!root.existsSync()) {
      throw FileSystemException('Project folder not found', root.path);
    }
    final file = File(path.join(root.path, 'settings.db'));
    if (readSettings && file.existsSync()) {
      _openSettings(file.path);
    }
  }
  final Directory root;
  final int maxBackupDatabaseBytes;
  Database? _settings;
  final bool _canRemember;
  final _sessionPrefs = <String, String>{};
  bool get temporarySettings => _canRemember && _settings == null;

  void _openSettings(String filename) {
    try {
      _settings = sqlite3.open(
        filename,
        mode: _canRemember ? OpenMode.readWriteCreate : OpenMode.readOnly,
      );
      if (_canRemember) {
        _settings!.execute(
          'CREATE TABLE IF NOT EXISTS settings(k TEXT PRIMARY KEY,v TEXT NOT NULL)',
        );
      }
      if (_settings!
          .select(
            "SELECT 1 FROM settings WHERE typeof(k)!='text' OR typeof(v)!='text' LIMIT 1",
          )
          .isNotEmpty) {
        _useSessionSettings();
      }
    } on SqliteException {
      _useSessionSettings();
    }
  }

  // Preferences are independent of the family databases. Keep a damaged
  // or locked file in place, and allow work with the projects themselves.
  void _useSessionSettings() {
    _settings?.close();
    _settings = null;
  }

  final _scope = Object();
  Object _identity(String id) =>
      (_scope, Platform.isWindows ? id.toLowerCase() : id);
  Database? active;
  String? current;
  String? pref(String k) {
    final settings = _settings;
    if (settings != null) {
      try {
        final value = settings.select('SELECT v FROM settings WHERE k=?', [
          k,
        ]).firstOrNull?['v'];
        if (value == null) {
          _sessionPrefs.remove(k);
          return null;
        }
        if (value is String) return _sessionPrefs[k] = value;
        _useSessionSettings();
      } on SqliteException {
        _useSessionSettings();
      }
    }
    return _sessionPrefs[k];
  }

  void setPref(String k, String v) {
    if (!_canRemember) throw StateError('Read-only settings');
    try {
      _settings?.execute('INSERT OR REPLACE INTO settings(k,v) VALUES(?,?)', [
        k,
        v,
      ]);
    } on SqliteException {
      _useSessionSettings();
    }
    _sessionPrefs[k] = v;
  }

  File _file(String id) {
    if (!validProjectId(id)) {
      throw const FormatException('Project ID');
    }
    return File(path.join(root.path, '$id.atlasdb'));
  }

  bool get hasProjectFiles =>
      root.listSync().whereType<File>().any((f) => projectFileId(f) != null);

  List<ProjectListing> listProjects() {
    final result = <ProjectListing>[];
    for (final file in root.listSync().whereType<File>()) {
      final id = projectFileId(file);
      if (id != null) result.add(_listing(file, id));
    }
    return result;
  }

  ProjectListing _listing(File file, String id) {
    var title = id;
    final stat = file.statSync();
    int? revision;
    ProjectIssue? issue;
    try {
      final db = sqlite3.open(file.path, mode: OpenMode.readOnly);
      try {
        final row = db.select('SELECT * FROM project').single;
        if (row['title'] is String) title = row['title'];
        if (row['revision'] is int) revision = row['revision'];
        // A readable title alone does not mean the project will open.
        title = _readProject(row).title;
      } finally {
        db.close();
      }
    } on UnsupportedProjectVersion {
      issue = ProjectIssue.unsupported;
    } on SqliteException catch (error) {
      issue = switch (error.resultCode) {
        5 || 6 => ProjectIssue.busy,
        1 || 11 || 26 => ProjectIssue.damaged,
        _ => ProjectIssue.inaccessible,
      };
    } on FileSystemException {
      issue = ProjectIssue.inaccessible;
    } catch (_) {
      issue = ProjectIssue.damaged;
    }
    return (
      id: id,
      title: title,
      issue: issue,
      revision: revision,
      modified: stat.modified,
      size: stat.size,
    );
  }

  Map<String, String> projects() => {
    for (final p in listProjects())
      if (p.issue == null) p.id: p.title,
  };

  List<String> damagedProjectFiles() => [
    for (final p in listProjects())
      if (p.issue == ProjectIssue.damaged) p.id,
  ]..sort();

  void deleteProject(String id, {ProjectListing? expected}) {
    if (current != null && _identity(id) == _identity(current!)) {
      throw StateError('Open another project before deleting this one.');
    }
    final file = _file(id);
    _withWriteLock(() {
      final actual = _listing(file, id);
      if ((expected != null && actual != expected) ||
          actual.issue == ProjectIssue.busy ||
          actual.issue == ProjectIssue.inaccessible) {
        throw StaleProjectEdit();
      }
      file.deleteSync();
    });
  }

  // SQLite cannot keep an open database handle across a Windows file delete.
  // Serialize the last check and unlink with writes from other Atlas processes.
  void _withWriteLock(void Function() action) {
    final lock = File(path.join(root.path, '.atlas-write.lock'))
        .openSync(mode: FileMode.append);
    try {
      lock.lockSync(FileLock.exclusive);
      action();
    } finally {
      lock.closeSync();
    }
  }

  static void _schema(Database db) {
    db.execute(
      'CREATE TABLE project(id INTEGER PRIMARY KEY CHECK(id=1),title TEXT NOT NULL,revision INTEGER NOT NULL,body TEXT NOT NULL)',
    );
    db.execute('CREATE TABLE media(hash TEXT PRIMARY KEY,data BLOB NOT NULL)');
  }

  String create(Transfer data) {
    data.atlas.validate();
    final id = newId(), file = _file(id), stage = File('${file.path}.tmp');
    final db = sqlite3.open(stage.path);
    try {
      try {
        _schema(db);
        db.execute('BEGIN');
        // A transfer can still contain the bytes of a removed draft file.
        // Only persist files referenced by the catalogue or a journal entry.
        final hashes = {
          for (final m in data.atlas.allFiles) m['hash'] as String,
        };
        for (final hash in hashes) {
          final bytes = data.blobs[hash];
          if (bytes == null) throw const FormatException('Missing media bytes');
          if (sha256.convert(bytes).toString() != hash) {
            throw const FormatException('Invalid media digest');
          }
          db.execute('INSERT INTO media VALUES(?,?)', [hash, bytes]);
        }
        db.execute('INSERT INTO project VALUES(1,?,0,?)', [
          data.atlas.title,
          jsonEncode(data.atlas.toJson()),
        ]);
        db.execute('COMMIT');
      } finally {
        db.close();
      }
      stage.renameSync(file.path);
    } finally {
      if (stage.existsSync()) stage.deleteSync();
    }
    return id;
  }

  Atlas open(String id, {bool remember = true, bool readOnly = false}) {
    final db = sqlite3.open(
      _file(id).path,
      mode: readOnly ? OpenMode.readOnly : OpenMode.readWrite,
    );
    try {
      final data = _load(db)..projectIdentity = _identity(id);
      if (remember && _canRemember) setPref('last', id);
      active?.close();
      active = db;
      current = id;
      return data;
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  Atlas _load(Database db) =>
      _readProject(db.select('SELECT * FROM project').single);

  Atlas _readProject(Row row) {
    final revision = row['revision'], body = row['body'];
    if (row['id'] is! int ||
        row['id'] != 1 ||
        revision is! int ||
        revision < 0) {
      throw const FormatException('Invalid project revision or key');
    }
    if (body is! String) throw const FormatException('Invalid project body');
    return _decodeBody(body)
      ..reconcileParentLinks()
      ..revision = revision;
  }

  Atlas _decodeBody(String encoded) {
    final body = jsonDecode(encoded);
    if (body is! Json || body['version'] is! int) {
      throw const FormatException('Invalid project header');
    }
    return Atlas.read(body);
  }

  Atlas? reloadIfChanged(int revision) {
    final db = active;
    if (db == null) return null;
    try {
      if (db
              .select('SELECT revision FROM project WHERE id=1')
              .single['revision'] ==
          revision) {
        return null;
      }
      return _load(db)..projectIdentity = _identity(current!);
    } on SqliteException catch (error) {
      if (error.resultCode == 5 || error.resultCode == 6) return null;
      rethrow;
    }
  }

  void checkRevision(int revision) {
    final db = active;
    if (db == null ||
        db
                .select('SELECT revision FROM project WHERE id=1')
                .singleOrNull?['revision'] !=
            revision) {
      throw StaleProjectEdit();
    }
  }

  T readAtRevision<T>(int revision, T Function() read) {
    final db = active;
    if (db == null) throw StaleProjectEdit();
    db.execute('BEGIN');
    try {
      checkRevision(revision);
      final result = read();
      db.execute('COMMIT');
      return result;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void appendJournalEntry(String projectId, Json entry) {
    final db = sqlite3.open(_file(projectId).path, mode: OpenMode.readWrite);
    try {
      final data = _load(db);
      data.journal.add(entry);
      _save(db, data, const {});
    } finally {
      db.close();
    }
  }

  void save(Atlas data, [Map<String, Uint8List> blobs = const {}]) {
    final db = active, id = current;
    if (db == null || id == null || data.projectIdentity != _identity(id)) {
      throw StaleProjectEdit();
    }
    _save(db, data, blobs);
  }

  void _save(Database db, Atlas data, Map<String, Uint8List> blobs) {
    // At the signed integer limit SQLite promotes revision + 1 to REAL.
    // Keep the original readable so it can be backed up into a new project.
    if (data.revision == 0x7fffffffffffffff) {
      throw StateError(
        'Dosažen limit revizí. Vytvořte zálohu a obnovte ji jako nový projekt. / '
        'Revision limit reached. Back up and restore as a new project.',
      );
    }
    data.validate();
    data.reconcileParentLinks();
    _withWriteLock(() => _write(db, data, blobs));
  }

  void _write(Database db, Atlas data, Map<String, Uint8List> blobs) {
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final b in blobs.entries) {
        if (sha256.convert(b.value).toString() != b.key) {
          throw const FormatException('Invalid media digest');
        }
        db.execute(
          'INSERT INTO media(hash,data) VALUES(?,?) '
          'ON CONFLICT(hash) DO UPDATE SET data=excluded.data WHERE data IS NOT excluded.data',
          [b.key, b.value],
        );
      }
      db.execute(
        'UPDATE project SET body=?,title=?,revision=revision+1 WHERE id=1 AND revision=?',
        [jsonEncode(data.toJson()), data.title, data.revision],
      );
      if (db.updatedRows != 1) {
        throw StaleProjectEdit();
      }
      final keep = data.allFiles.map((e) => e['hash']).toSet();
      for (final row in db.select('SELECT hash FROM media')) {
        if (!keep.remove(row['hash'])) {
          db.execute('DELETE FROM media WHERE hash=?', [row['hash']]);
        }
      }
      if (keep.isNotEmpty) throw const FormatException('Missing media bytes');
      db.execute('COMMIT');
      data.revision++;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  Uint8List bytes(String hash) {
    final db = active;
    if (db == null) throw StaleProjectEdit();
    final blob = db.select('SELECT data FROM media WHERE hash=?', [
      hash,
    ]).singleOrNull?['data'];
    if (blob is Uint8List && sha256.convert(blob).toString() == hash) {
      return blob;
    }
    final attachment = _load(db).allFiles
        .where((m) => m['hash'] == hash)
        .firstOrNull;
    final name = safeName(attachment?['name']?.toString() ?? hash);
    throw FormatException(
      'Chybějící nebo poškozená příloha / Missing or damaged attachment · $name',
    );
  }

  Future<Uint8List> backupInBackground(int revision) {
    // Keep the live SQLite handles on the UI isolate. The worker only needs
    // the original project path and revision, even if the user switches tabs.
    final id = current;
    if (id == null) throw StaleProjectEdit();
    final directory = root.path, limit = maxBackupDatabaseBytes;
    return Isolate.run(() {
      final reader = Vault.existing(
        Directory(directory),
        readSettings: false,
        maxBackupDatabaseBytes: limit,
      );
      final db = sqlite3.open(reader._file(id).path, mode: OpenMode.readOnly);
      try {
        return reader._backup(db, expectedRevision: revision);
      } finally {
        db.close();
      }
    }, debugName: 'Atlas backup');
  }

  Uint8List backup() => _backup(active!);

  Uint8List _backup(Database db, {int? expectedRevision}) {
    final file = File(path.join(root.path, '${newId()}.snapshot'));
    try {
      db.execute('VACUUM INTO ?', [file.path]);
      _checkBackupSize(file.lengthSync());
      // Check the immutable snapshot before offering to overwrite a good copy.
      _inspectSnapshot(
        file,
        keepBlobs: false,
        expectedRevision: expectedRevision,
      );
      final body = file.readAsBytesSync();
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('project.sqlite', body))
        ..addFile(
          ArchiveFile.string(
            'manifest.json',
            jsonEncode({
              'format': 'family-atlas',
              'version': 1,
              'sha256': sha256.convert(body).toString(),
            }),
          ),
        );
      return ZipEncoder().encodeBytes(archive);
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  }

  Future<void> writeExport(
    File destination,
    Uint8List bytes, {
    void Function()? beforeWrite,
  }) async {
    final basename = path.basename(destination.path).toLowerCase();
    // Windows treats trailing periods and spaces as part of the same name.
    final name = Platform.isWindows
        ? basename.replaceFirst(RegExp(r'[. ]+$'), '')
        : basename;
    final databaseName = name.replaceFirst(RegExp(r'-(journal|wal|shm)$'), '');
    // A previous installation can keep projects in a second vault. Its
    // databases are just as important as those listed in the active vault.
    final projectFile = databaseName.endsWith('.atlasdb');
    final settings =
        databaseName == 'settings.db' || name == '.atlas-write.lock';
    if ((projectFile &&
            validProjectId(path.basenameWithoutExtension(databaseName))) ||
        (projectFile || settings) &&
            (FileSystemEntity.identicalSync(
                  destination.parent.resolveSymbolicLinksSync(),
                  root.resolveSymbolicLinksSync(),
                ) ||
                settings &&
                    destination.parent.listSync().whereType<File>().any(
                      (file) => projectFileId(file) != null,
                    ))) {
      throw const FormatException(
        'Vyberte jiné umístění mimo databázi Atlasu. / Choose a destination outside the Atlas database.',
      );
    }

    beforeWrite?.call();
    // The macOS sandbox grants access to the selected file only.
    if (Platform.isMacOS) {
      await destination.writeAsBytes(bytes, flush: true);
      return;
    }
    // Finish writing on the same volume before replacing any existing copy.
    final stage = File(path.join(destination.parent.path, '.${newId()}.tmp'));
    await stage.create(exclusive: true);
    try {
      await stage.writeAsBytes(bytes, flush: true);
      if (beforeWrite == null) {
        stage.renameSync(destination.path);
      } else {
        // Keep another Atlas process from committing between check and rename.
        _withWriteLock(() {
          beforeWrite();
          stage.renameSync(destination.path);
        });
      }
    } finally {
      if (stage.existsSync()) stage.deleteSync();
    }
  }

  void _checkBackupSize(int size) {
    if (size > maxBackupDatabaseBytes) {
      throw FormatException(
        'Databáze přesahuje limit zálohy / Backup database exceeds the size limit ($maxBackupDatabaseBytes B).',
      );
    }
  }

  Transfer inspectBackup(List<int> input) {
    final Uint8List b;
    try {
      b = _backupContents(input);
    } on ArchiveException {
      throw const FormatException('Poškozený archiv / Damaged backup archive');
    }
    final file = File(path.join(root.path, '${newId()}.inspect'));
    try {
      file.writeAsBytesSync(b);
      return _inspectSnapshot(file, keepBlobs: true);
    } finally {
      if (file.existsSync()) file.deleteSync();
    }
  }

  Uint8List _backupContents(List<int> input) {
    final decoder = ZipDecoder();
    final z = decoder.decodeBytes(input, verify: true);
    final entry = z.findFile('project.sqlite'),
        manifest = z.findFile('manifest.json');
    // The archive index collapses duplicate file names. Check the original
    // directory too, so different readers cannot select different snapshots.
    if (decoder.directory.fileHeaders.length != 2 ||
        z.length != 2 ||
        entry == null ||
        manifest == null ||
        !entry.isFile ||
        entry.isSymbolicLink ||
        !manifest.isFile ||
        manifest.isSymbolicLink ||
        manifest.size > 8192) {
      throw const FormatException('Invalid backup');
    }
    _checkBackupSize(entry.size);
    final m = jsonDecode(utf8.decode(manifest.content));
    if (m is! Json ||
        m['format'] != 'family-atlas' ||
        m['version'] is! int ||
        m['version'] != 1 ||
        m['sha256'] is! String) {
      throw const FormatException('Backup version');
    }
    final b = entry.content;
    if (sha256.convert(b).toString() != m['sha256']) {
      throw const FormatException('Backup checksum');
    }
    return b;
  }

  Transfer _inspectSnapshot(
    File file, {
    required bool keepBlobs,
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
      final project = db.select('SELECT * FROM project').singleOrNull;
      if (project == null) throw const FormatException('Invalid project count');
      if (expectedRevision != null && project['revision'] != expectedRevision) {
        throw StaleProjectEdit();
      }
      // Apply the same checks and legacy migrations as a normal project open.
      // A restore always starts a new project with revision zero.
      final result = Transfer(
        _readProject(project)..revision = 0,
        'Rodinný atlas 1',
      );
      final seen = <String>{};
      for (final attachment in result.atlas.allFiles) {
        final hash = attachment['hash'];
        if (hash is String && !seen.add(hash)) continue;
        final blob = db.select('SELECT data FROM media WHERE hash=?', [
          hash,
        ]).singleOrNull?['data'];
        if (blob is! Uint8List || sha256.convert(blob).toString() != hash) {
          final name = safeName(attachment['name']?.toString() ?? '');
          throw FormatException(
            'Chybějící nebo poškozená příloha / Missing or damaged attachment · $name',
          );
        }
        if (keepBlobs) result.blobs[hash] = blob;
      }
      return result;
    } finally {
      db.close();
    }
  }

  void close() {
    active?.close();
    _settings?.close();
  }
}
