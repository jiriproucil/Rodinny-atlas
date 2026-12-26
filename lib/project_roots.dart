import 'dart:io';

import 'package:path/path.dart' as path;

final _projectIdPattern = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

bool validProjectId(String id) => _projectIdPattern.hasMatch(id);

String? projectFileId(File file) {
  final extension = path.extension(file.path);
  if ((Platform.isWindows ? extension.toLowerCase() : extension) !=
      '.atlasdb') {
    return null;
  }
  final id = path.basenameWithoutExtension(file.path);
  return validProjectId(id) ? id : null;
}

// Keep Windows storage independent of future changes to the EXE's publisher.
// Never copy or merge databases at startup. A junction can expose one vault
// through multiple paths, in which case it must be offered only once.
List<Directory> windowsProjectRoots(String roaming) {
  if (roaming.trim().isEmpty) {
    throw const FileSystemException('APPDATA is not set');
  }
  const publisher = 'jiriproucil';
  final base = Directory(roaming);
  // Only check direct publisher directories, never recurse through AppData.
  final alternateNames = <String>[];
  if (base.existsSync()) {
    final variant = RegExp('^$publisher[a-z0-9]+\$', caseSensitive: false);
    for (final entry
        in base.listSync(followLinks: false).whereType<Directory>()) {
      final name = path.basename(entry.path);
      if (variant.hasMatch(name)) alternateNames.add(name);
    }
    alternateNames.sort();
  }
  final candidates = [
    for (final name in [publisher, ...alternateNames, 'cz.rodinnyatlas'])
      Directory(path.join(roaming, name, 'Family Atlas', 'Atlas')),
  ];
  final resolved = <String>{};
  final projects = <Directory>[], settings = <Directory>[];
  for (final dir in candidates) {
    if (!dir.existsSync()) continue;
    final target = dir.resolveSymbolicLinksSync();
    if (!resolved.add(Platform.isWindows ? target.toLowerCase() : target)) {
      continue;
    }
    if (dir.listSync().whereType<File>().any((f) => projectFileId(f) != null)) {
      projects.add(dir);
    } else if (File(path.join(dir.path, 'settings.db')).existsSync()) {
      settings.add(dir);
    }
  }
  return projects.isNotEmpty
      ? projects
      : [settings.firstOrNull ?? candidates.first];
}
