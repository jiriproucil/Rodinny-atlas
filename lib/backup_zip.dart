import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Finish a single-volume ZIP64 written without an archive comment.
/// archive 4.7.1 sets only the second disk number in the legacy end record
/// to 0xffff. Some readers (including .NET) reject the two different disk
/// numbers as a split archive before looking at the ZIP64 record.
void finishSingleVolumeZip64(File archive) {
  final file = archive.openSync(mode: FileMode.append);
  try {
    const locator = ZipDirectory.zip64EocdLocatorSize;
    const size = locator + ZipDirectory.eocdSize;
    final start = file.lengthSync() - size;
    file.setPositionSync(start);
    final tail = ByteData.sublistView(file.readSync(size));
    if (tail.lengthInBytes != size ||
        tail.getUint32(0, Endian.little) !=
            ZipDirectory.zip64EocdLocatorSignature ||
        tail.getUint32(16, Endian.little) != 1 ||
        tail.getUint32(locator, Endian.little) != ZipDirectory.eocdSignature ||
        tail.getUint16(locator + 4, Endian.little) != 0 ||
        tail.getUint16(locator + 20, Endian.little) != 0) {
      throw const FormatException('Incomplete ZIP64 archive');
    }
    if (tail.getUint16(locator + 6, Endian.little) == 0xffff) {
      file.setPositionSync(start + locator + 6);
      file.writeFromSync(const [0, 0]);
      file.flushSync();
    }
  } finally {
    file.closeSync();
  }
}
