// Use the very same SQLite library that owns Database.handle. A system
// SQLite library cannot safely operate on the package's native handles.
@DefaultAsset('package:sqlite3/src/ffi/libsqlite3.g.dart')
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';
import 'package:sqlite3/sqlite3.dart';

typedef _Blob = Pointer<Void>;
typedef _BlobIo = Int Function(_Blob, Pointer<Uint8>, Int, Int);

@Native<
  Int Function(
    Pointer<Void>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Pointer<Utf8>,
    Int64,
    Int,
    Pointer<_Blob>,
  )
>(symbol: 'sqlite3_blob_open')
external int _open(
  Pointer<Void> db,
  Pointer<Utf8> schema,
  Pointer<Utf8> table,
  Pointer<Utf8> column,
  int row,
  int write,
  Pointer<_Blob> out,
);

@Native<Int Function(_Blob)>(symbol: 'sqlite3_blob_bytes')
external int _bytes(_Blob blob);

@Native<_BlobIo>(symbol: 'sqlite3_blob_read')
external int _read(_Blob blob, Pointer<Uint8> data, int length, int offset);

@Native<_BlobIo>(symbol: 'sqlite3_blob_write')
external int _write(_Blob blob, Pointer<Uint8> data, int length, int offset);

@Native<Int Function(_Blob)>(symbol: 'sqlite3_blob_close')
external int _close(_Blob blob);

@Native<Pointer<Utf8> Function(Pointer<Void>)>(symbol: 'sqlite3_errmsg')
external Pointer<Utf8> _errorMessage(Pointer<Void> db);

void _check(Database db, int result) {
  if (result != 0) {
    throw SqliteException(
      extendedResultCode: result,
      message: _errorMessage(db.handle.cast()).toDartString(),
      operation: 'processing backup media',
    );
  }
}

/// Verify one attachment, optionally copying it into a new project's media
/// table. The caller must roll back the destination on failure, including false.
bool verifyBackupMedia(Database source, String hash, {Database? destination}) {
  final row = source.select(
    'SELECT rowid, typeof(data) AS kind FROM main.media WHERE hash=? LIMIT 2',
    [hash],
  ).singleOrNull;
  final rowId = row?['rowid'];
  if (rowId is! int || row?['kind'] != 'blob') return false;

  return using((arena) {
    final schema = 'main'.toNativeUtf8(allocator: arena);
    final table = 'media'.toNativeUtf8(allocator: arena);
    final column = 'data'.toNativeUtf8(allocator: arena);
    final handle = arena<_Blob>();
    _Blob open(Database db, int id, {required bool write}) {
      _check(
        db,
        _open(
          db.handle.cast(),
          schema,
          table,
          column,
          id,
          write ? 1 : 0,
          handle,
        ),
      );
      return handle.value;
    }

    final input = open(source, rowId, write: false);
    try {
      final length = _bytes(input);
      _Blob? output;
      if (destination != null) {
        destination.execute(
          'INSERT INTO main.media(hash,data) VALUES(?,zeroblob(?))',
          [hash, length],
        );
        output = open(destination, destination.lastInsertRowId, write: true);
      }
      try {
        late Digest result;
        final digest = sha256.startChunkedConversion(
          ChunkedConversionSink<Digest>.withCallback((d) => result = d.single),
        );
        if (length > 0) {
          final size = min(length, 256 * 1024);
          final buffer = arena<Uint8>(size);
          final view = buffer.asTypedList(size);
          for (var offset = 0; offset < length; offset += size) {
            final n = min(size, length - offset);
            _check(source, _read(input, buffer, n, offset));
            digest.addSlice(view, 0, n, false);
            if (output != null) {
              _check(destination!, _write(output, buffer, n, offset));
            }
          }
        }
        digest.close();
        return result.toString() == hash;
      } finally {
        if (output != null) _check(destination!, _close(output));
      }
    } finally {
      _check(source, _close(input));
    }
  });
}
