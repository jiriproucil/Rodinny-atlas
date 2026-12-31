import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as path;
import 'package:sqlite3/sqlite3.dart';

import 'backup_media.dart';
import 'backup_zip.dart';
import 'model.dart';
import 'project_roots.dart';

part 'backup.dart';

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
  Vault(this.root, {this.maxBackupDatabaseBytes = backupDatabaseLimit})
    : _canRemember = true {
    root.createSync(recursive: true);
    _openSettings(path.join(root.path, 'settings.db'));
  }
  Vault.existing(
    this.root, {
    bool readSettings = true,
    this.maxBackupDatabaseBytes = backupDatabaseLimit,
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
    final atlas = Atlas.read(body);
    // Unlike optional fields inside individual records, these lists are
    // always written, even when empty. Losing one must not turn a damaged
    // project or backup into a valid, partially empty draft.
    for (final section in const [
      'people',
      'families',
      'sources',
      'citations',
      'journal',
      'media',
    ]) {
      if (body[section] == null) {
        throw FormatException(
          'V projektu chybí seznam / Missing project list · $section',
        );
      }
    }
    return atlas;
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
      if (!db.autocommit) db.execute('ROLLBACK');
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
    db.execute('PRAGMA busy_timeout = 1500');
    try {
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
            // A damaged table can have lost its unique key. A second row
            // for a referenced hash would delete the first one as well.
            if (db.updatedRows != 1) {
              throw const FormatException(
                'Poškozená tabulka příloh / Damaged attachment table',
              );
            }
          }
        }
        if (keep.isNotEmpty) throw const FormatException('Missing media bytes');
        db.execute('COMMIT');
        data.revision++;
      } catch (_) {
        // SQLite can already have rolled back on disk full or an I/O error.
        // A second rollback would hide the original reason the save failed.
        if (!db.autocommit) db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      db.execute('PRAGMA busy_timeout = 0');
    }
  }

  // SQLite can report BLOB lengths without loading the attachments into Dart.
  Map<String, int> mediaSizes() {
    final db = active;
    if (db == null) return const {};
    try {
      return {
        for (final row in db.select(
          'SELECT hash, length(data) AS size FROM media',
        ))
          if (row['hash'] is String && row['size'] is int)
            row['hash'] as String: row['size'] as int,
      };
    } on SqliteException {
      // The list remains usable even if size metadata is temporarily unavailable.
      return const {};
    }
  }

  static Uint8List? _verifiedBytes(Database db, String hash) {
    final blob = db.select('SELECT data FROM media WHERE hash=?', [
      hash,
    ]).singleOrNull?['data'];
    return blob is Uint8List && sha256.convert(blob).toString() == hash
        ? blob
        : null;
  }

  // Moving across a tree can reveal several large photos at once. Keep
  // reading and checking the originals off the UI isolate.
  Future<Uint8List> portraitBytes(String hash) {
    final id = current;
    if (id == null) throw StaleProjectEdit();
    final filename = _file(id).path;
    return Isolate.run(() {
      final db = sqlite3.open(filename, mode: OpenMode.readOnly);
      try {
        db.execute('PRAGMA busy_timeout = 1500');
        return _verifiedBytes(db, hash) ??
            (throw const FormatException('Missing or damaged portrait'));
      } finally {
        db.close();
      }
    }, debugName: 'Atlas portrait');
  }

  Uint8List bytes(String hash) {
    final db = active;
    if (db == null) throw StaleProjectEdit();
    final blob = _verifiedBytes(db, hash);
    if (blob != null) return blob;
    final attachment = _load(db).allFiles
        .where((m) => m['hash'] == hash)
        .firstOrNull;
    final name = safeName(attachment?['name']?.toString() ?? hash);
    throw FormatException(
      'Chybějící nebo poškozená příloha / Missing or damaged attachment · $name',
    );
  }

  Future<File> backupInBackground(int revision) {
    // Capture only plain paths and the revision. Live SQLite connections stay
    // on the main isolate, even if the user switches projects during export.
    final id = current;
    if (id == null) throw StaleProjectEdit();
    final directory = root.path, limit = maxBackupDatabaseBytes;
    return Isolate.run(() {
      final reader = Vault.existing(
        Directory(directory),
        readSettings: false,
        maxBackupDatabaseBytes: limit,
      );
      try {
        reader.open(id, readOnly: true, remember: false);
        return reader.backupFileSync(expectedRevision: revision);
      } finally {
        reader.close();
      }
    }, debugName: 'Atlas backup');
  }

  Future<void> writeExport(
    File destination,
    Uint8List bytes, {
    void Function()? beforeWrite,
  }) => _writeExport(
    destination,
    (target) => target.writeAsBytes(bytes, flush: true),
    beforeWrite,
  );

  Future<void> writeBackup(
    File destination,
    File source, {
    void Function()? beforeWrite,
  }) => _writeExport(destination, (target) async {
    final length = await source.length();
    await source.copy(target.path);
    if (await target.length() != length) {
      throw const FileSystemException('Incomplete backup');
    }
    final handle = await target.open(mode: FileMode.append);
    try {
      await handle.flush();
    } finally {
      await handle.close();
    }
  }, beforeWrite);

  bool _isOtherVault(Directory directory) {
    // Windows discovery also recognises an Atlas folder containing only
    // settings, e.g. while its last project is temporarily unavailable.
    if (path.basename(directory.path).toLowerCase() == 'atlas' &&
        File(path.join(directory.path, 'settings.db')).existsSync()) {
      return true;
    }
    return directory.listSync().whereType<File>().any(
      (file) => projectFileId(file) != null,
    );
  }

  Future<void> _writeExport(
    File destination,
    Future<void> Function(File) write,
    void Function()? beforeWrite,
  ) async {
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
                settings && _isOtherVault(destination.parent))) {
      throw const FormatException(
        'Vyberte jiné umístění mimo databázi Atlasu. / Choose a destination outside the Atlas database.',
      );
    }

    beforeWrite?.call();
    // The macOS sandbox grants access to the selected file only.
    if (Platform.isMacOS) {
      await write(destination);
      return;
    }
    // Finish writing on the same volume before replacing any existing copy.
    final stage = File(path.join(destination.parent.path, '.${newId()}.tmp'));
    await stage.create(exclusive: true);
    try {
      await write(stage);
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

  void close() {
    active?.close();
    _settings?.close();
  }
}
