import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'model.dart';
import 'store.dart';

String decodeGedPath(String s) {
  if (!s.contains('%')) return s;
  try {
    return Uri.decodeComponent(s);
  } catch (_) {
    return s;
  }
}

// Index the original selection, keeping even two files with the same basename.
// Prefer exact names to case-insensitive matches and old Atlas M<number>- aliases.
Map<String, List<int>> gedSidecarCandidates(
  Iterable<String> references,
  List<String> fileNames, {
  bool? legacy,
}) {
  final exact = <String, List<int>>{}, folded = <String, List<int>>{};
  for (final (index, file) in fileNames.indexed) {
    final name = safeName(file);
    (exact[name] ??= []).add(index);
    (folded[name.toLowerCase()] ??= []).add(index);
  }
  final oldPrefix = RegExp(r'^m\d+-', caseSensitive: false);
  final result = <String, List<int>>{};
  for (final reference in references) {
    // GEDCOM 7 uses URI paths. Legacy paths can contain a literal %20
    // or come from a writer that applied URI escaping. Surface both choices.
    final names = {
      if (legacy != false) safeName(reference),
      safeName(decodeGedPath(reference)),
    };
    List<int> lookup(Iterable<String> keys) => {
      for (final name in keys) ...?(exact[name] ?? folded[name.toLowerCase()]),
    }.toList();
    var matches = lookup(names);
    if (matches.isEmpty) {
      matches = lookup(names.map((name) => name.replaceFirst(oldPrefix, '')));
    }
    if (matches.isNotEmpty) result[reference] = matches;
  }
  return result;
}

String _mediaExtension(String rawName, String form) {
  const extensions = {
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/gif': 'gif',
    'image/webp': 'webp',
    'image/bmp': 'bmp',
    'image/tiff': 'tif',
    'audio/wav': 'wav',
    'application/pdf': 'pdf',
    'text/plain': 'txt',
    'text/markdown': 'md',
    'md': 'md',
    'markdown': 'md',
    'png': 'png',
    'jpg': 'jpg',
    'jpeg': 'jpg',
    'gif': 'gif',
    'webp': 'webp',
    'bmp': 'bmp',
    'ole': 'ole',
    'pcx': 'pcx',
    'tif': 'tif',
    'tiff': 'tif',
    'wav': 'wav',
    'pdf': 'pdf',
    'txt': 'txt',
  };
  if (rawName.startsWith('data:')) {
    // A generic data URI can still have a precise GEDCOM format or title.
    final end = rawName.indexOf(RegExp(r'[;,]'), 5);
    if (end > 5) {
      final ext = extensions[rawName.substring(5, end).toLowerCase()];
      if (ext != null) return ext;
    }
  } else {
    final base = safeName(rawName);
    final dot = base.lastIndexOf('.');
    if (dot > 0 && dot < base.length - 1) {
      return base.substring(dot + 1).toLowerCase();
    }
  }
  return extensions[form.split(';').first.trim().toLowerCase()] ?? '';
}

class _Tag {
  _Tag(this.key, this.value, this.id, this._unescape);
  final String key, value, id;
  final String Function(String) _unescape;
  final sub = <_Tag>[];
  bool used = false;
  Iterable<_Tag> matching(Set<String> keys) =>
      sub.where((n) => keys.contains(n.key)).map((e) {
        e.used = true;
        return e;
      });
  List<_Tag> all(String key) => matching({key}).toList();
  _Tag? first(String key) {
    final tag = sub.where((n) => n.key == key).firstOrNull;
    if (tag != null) tag.used = true;
    return tag;
  }

  String one(String key) => first(key)?.text() ?? '';
  String text() {
    final s = StringBuffer(_unescape(value));
    for (final n in sub.where((n) => n.key == 'CONC' || n.key == 'CONT')) {
      n.used = true;
      if (n.key == 'CONT') s.write('\n');
      s.write(_unescape(n.value));
    }
    return s.toString();
  }
}

// Slashes delimit a surname in GEDCOM. Some writers only supply the
// structured pieces, or repeat them in a display name without slashes.
(String, String, String) _nameParts(_Tag? name) {
  if (name == null) return ('', '', '');
  final parts = name.text().split('/');
  String complete(String explicit, String key) {
    final tag = name.first(key);
    if (tag == null) return explicit;
    final piece = tag.text().trim();
    if (explicit.isEmpty) return piece;
    // Keep an explicit spelling and report an unconsumed alternative.
    if (piece.isNotEmpty && piece != explicit) tag.used = false;
    return explicit;
  }

  var given = parts.first.trim();
  if (parts.length > 1) {
    return (
      complete(given, 'GIVN'),
      complete(parts[1].trim(), 'SURN'),
      complete(parts.skip(2).join(' ').trim(), 'NSFX'),
    );
  }
  String takeTrailing(String key) {
    final tag = name.first(key);
    final piece = tag?.text().trim() ?? '';
    if (piece.isEmpty) return '';
    final lower = given.toLowerCase(), token = piece.toLowerCase();
    if (lower == token || lower.endsWith(' $token')) {
      final start = given.length - piece.length;
      final spelling = given.substring(start);
      given = given.substring(0, start).trimRight();
      return spelling;
    }
    // Keep an ambiguous display name intact, e.g. a surname-first name.
    if (' $lower '.contains(' $token ') || lower.contains('$token,')) {
      tag!.used = false;
      return '';
    }
    return piece;
  }

  final suffix = takeTrailing('NSFX');
  final family = takeTrailing('SURN');
  return (complete(given, 'GIVN'), family, suffix);
}

const eventTags = {
  'BIRT',
  'DEAT',
  'RESI',
  'BAPM',
  'CHR',
  'BURI',
  'OCCU',
  'EVEN',
  'EDUC',
  'EMIG',
  'IMMI',
};

const _maxGedZipBytes = 1024 * 1024 * 1024;
int _gedZipSize(int current, int added, [int limit = _maxGedZipBytes]) {
  if (added < 0 ||
      added > _maxGedZipBytes - current ||
      added > limit - current) {
    throw const FormatException(
      'GEDZIP · Rozbalený obsah přesahuje limit / Uncompressed size exceeds limit',
    );
  }
  return current + added;
}

// Android's document picker may append .zip based on the content type,
// inserting a copy number before it when a file already exists.
final _gedZipSuffix = RegExp(
  r'\.(?:gdz|gedzip)(?:( \(\d+\))?\.zip)?$',
  caseSensitive: false,
);

bool isGedZipName(String name) => _gedZipSuffix.hasMatch(name);

PortraitCrop? _gedPortraitCrop(String? value) {
  final fields = value
      ?.trim()
      .split(RegExp(r'\s+'))
      .map(double.tryParse)
      .toList();
  if (fields case [double x, double y, double zoom]) {
    if (x >= 0 && x <= 1 && y >= 0 && y <= 1 && zoom >= 1 && zoom <= 5) {
      return (x: x, y: y, zoom: zoom);
    }
  }
  return null;
}

Transfer readExchange(
  Uint8List input,
  String filename, {
  Map<String, Uint8List> sidecars = const {},
  bool sidecarsByReference = false,
}) {
  var bytes = input;
  final media = <String, Uint8List>{};
  final zipped = isGedZipName(filename);
  if (zipped) {
    // Archive contents are decoded lazily. Verify CRC and declared size on
    // each read, including gedcom.ged, before computing new attachment hashes.
    final decoder = ZipDecoder();
    final z = decoder.decodeBytes(bytes, verify: true);
    // Archive's filename index has already collapsed duplicate entries.
    final paths = <String>{};
    for (final header in decoder.directory.fileHeaders) {
      if (!paths.add(header.filename)) {
        throw FormatException(
          'GEDZIP · Duplicitní cesta / Duplicate path · ${header.filename}',
        );
      }
    }
    var total = 0;
    for (final entry in z.files) {
      total = _gedZipSize(total, entry.size);
    }
    final main = z.findFile('gedcom.ged');
    if (main == null || !main.isFile || main.isSymbolicLink) {
      throw const FormatException('gedcom.ged missing');
    }
    bytes = main.content;
    for (final f in z.files) {
      // Link contents are a target path, not the requested attachment.
      if (!f.isFile || f.isSymbolicLink || f == main) continue;
      media[f.name] = f.content;
    }
  }
  // The decoder consumes the leading BOM. A later U+FEFF is part of the text.
  final text = utf8.decode(bytes);
  if (text.trimLeft().startsWith('{')) {
    return _strom(jsonDecode(text), filename);
  }
  final roots = <_Tag>[], stack = <_Tag>[];
  var legacyText = false;
  String unescape(String value) {
    if (legacyText) return value.replaceAll('@@', '@');
    return value.startsWith('@@') ? value.substring(1) : value;
  }

  // LineSplitter handles CR and LF. Keep Unicode line and paragraph
  // separators inside a field, including text copied from documents.
  final linePattern = RegExp(
    r'^(\d+) (?:@([^@]+)@ )?([^ ]+)(?: (.*))?$',
    dotAll: true,
  );
  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) continue;
    final m = linePattern.firstMatch(line);
    if (m == null) throw const FormatException('Invalid GEDCOM line');
    final depth = int.parse(m[1]!);
    if (depth > stack.length) {
      throw const FormatException('Invalid GEDCOM level');
    }
    final n = _Tag(m[3]!, m[4] ?? '', m[2] ?? '', unescape);
    if (depth == 0) {
      roots.add(n);
    } else {
      stack[depth - 1].sub.add(n);
    }
    stack.length = depth;
    stack.add(n);
  }
  if (roots.firstOrNull?.key != 'HEAD' || roots.lastOrNull?.key != 'TRLR') {
    throw const FormatException('GEDCOM header/trailer');
  }
  final rawVersion = roots.first.all('GEDC').firstOrNull?.one('VERS') ?? '';
  legacyText = rawVersion == '5.5.1';
  if (rawVersion != '5.5.1' && !rawVersion.startsWith('7.')) {
    throw FormatException('GEDCOM $rawVersion');
  }
  final title = zipped
      ? filename.replaceFirstMapped(_gedZipSuffix, (match) => match[1] ?? '')
      : filename.replaceFirst(RegExp(r'\.[^.]+$'), '');
  final atlas = Atlas(title),
      out = Transfer(atlas, '${zipped ? "GEDZIP" : "GEDCOM"} $rawVersion');
  final byId = <String, _Tag>{};
  for (final n in roots.where((n) => n.id.isNotEmpty)) {
    if (byId.containsKey(n.id)) throw FormatException('Duplicate @${n.id}@');
    byId[n.id] = n;
  }
  String ptr(String v) => v.length > 2 && v.startsWith('@') && v.endsWith('@')
      ? v.substring(1, v.length - 1)
      : '';
  _Tag? resolve(_Tag link, String expected) {
    final target = byId[ptr(link.value)];
    if (target == null || target.key != expected) {
      out.warn('${link.key} → $expected · ${link.value}');
      return null;
    }
    return target;
  }

  final pointerPattern = RegExp(r'^@[^@\s]+@$');
  String notes(_Tag n) {
    final lines = <String>[];
    for (final e in n.matching(const {'NOTE', 'SNOTE'})) {
      if (e.key == 'SNOTE' ||
          (legacyText && pointerPattern.hasMatch(e.value))) {
        final shared = resolve(e, e.key);
        if (shared == null) continue;
        shared.used = true;
        lines.add(shared.text());
      } else {
        lines.add(e.text());
      }
    }
    return lines.join('\n');
  }

  // Each FILE node belongs to a distinct multimedia record, even when two
  // records point to the same bytes. Transfer.attach deduplicates by SHA-256.
  final mediaCache = <_Tag, String>{};
  List<String> objects(_Tag n, {bool standalone = false, Person? person}) {
    final ids = <String>{};
    final links = standalone ? [n] : n.matching(const {'OBJE', '_ATLAS_MEDIA'});
    for (final link in links) {
      final obj = standalone || link.value.isEmpty
          ? link
          : resolve(link, link.key);
      if (obj == null) continue;
      obj.used = true;
      final files = obj.matching(const {'FILE', '_FILE'}).toList();
      for (final f in files) {
        final cached = mediaCache[f];
        if (cached != null) {
          ids.add(cached);
          continue;
        }
        final name = f.text();
        final form = f.one('FORM');
        // In a 5.5.1 inline multimedia link, TITL can be a sibling of FILE.
        final title =
            f.first('TITL')?.text() ??
            (legacyText && files.length == 1 ? obj.one('TITL') : '');
        final embedded = name.startsWith('data:');
        final decoded = legacyText || embedded ? name : decodeGedPath(name);
        // Physical names in GEDCOM 7 are decoded exactly once. Falling back
        // to the raw URI could link a different scan named literally "%20".
        var b = media[decoded];
        try {
          if (embedded) {
            b = UriData.parse(name).contentAsBytes();
          }
        } catch (_) {
          b = null;
        }
        // The picker records choices (including skips) by original reference.
        b ??= sidecars[sidecarsByReference ? name : decoded];
        if (b == null) {
          out.warn('FILE · $name');
          continue;
        }
        final ext = _mediaExtension(decoded, form);
        String label;
        if (title.isNotEmpty) {
          final suffixMatches =
              title.toLowerCase().endsWith('.$ext') ||
              (ext == 'md' && title.toLowerCase().endsWith('.markdown')) ||
              ({'tif', 'tiff'}.contains(ext) &&
                  RegExp(r'\.tiff?$', caseSensitive: false).hasMatch(title)) ||
              ({'jpg', 'jpeg'}.contains(ext) &&
                  RegExp(r'\.jpe?g$', caseSensitive: false).hasMatch(title));
          label = ext.isEmpty || suffixMatches ? title : '$title.$ext';
        } else if (embedded) {
          label = switch (ext) {
            '' => 'attachment.bin',
            'md' || 'txt' || 'pdf' => 'document.$ext',
            'wav' => 'audio.wav',
            _ => 'image.$ext',
          };
        } else {
          final base = safeName(decoded);
          label = ext.isNotEmpty && !base.toLowerCase().endsWith('.$ext')
              ? '$base.$ext'
              : base;
        }
        final id = out.attach(label, b);
        final caption = notes(obj);
        if (caption.isNotEmpty) atlas.media.last['caption'] = caption;
        mediaCache[f] = id;
        ids.add(id);
      }
      // The marker belongs to a person's link. A second person can share
      // the same file without selecting it as their own portrait.
      final marker = person == null ? null : link.first('_ATLAS_PORTRAIT');
      if (person != null && marker != null && marker.text() == 'Y') {
        final id = files.length == 1 ? mediaCache[files.single] : null;
        if (id == null ||
            (person.portraitId != null && person.portraitId != id)) {
          out.warn('_ATLAS_PORTRAIT · ${person.id}');
        } else {
          person.portraitId = id;
          final crops = marker.all('_ATLAS_CROP');
          if (crops.isNotEmpty) {
            final crop = _gedPortraitCrop(crops.singleOrNull?.text());
            if (crop == null ||
                (person.portraitCrop != null && person.portraitCrop != crop)) {
              out.warn('_ATLAS_CROP · ${person.id}');
            } else {
              person.portraitCrop = crop;
            }
          }
        }
      }
    }
    return ids.toList();
  }

  final sourceIds = <_Tag, String>{};
  for (final n in roots.where((e) => e.key == 'SOUR')) {
    n.used = true;
    final repo = n.first('REPO');
    final record = repo == null ? null : resolve(repo, 'REPO');
    if (record != null) record.used = true;
    final callNumber = repo?.one('CALN') ?? '';
    final sid = n.id.isEmpty ? newId() : n.id;
    sourceIds[n] = sid;
    atlas.sources.add({
      'id': sid,
      'title': n.one('TITL'),
      'archive': record?.one('NAME') ?? '',
      'author': n.one('AUTH'),
      'abbr': n.one('ABBR'),
      'ref': callNumber.trim().isEmpty ? n.one('_REF') : callNumber,
      'media': objects(n),
    });
  }
  Json citationData(_Tag link, String sid) => {
    'source': sid,
    'page': link.one('PAGE'),
    'text': [
      for (final field in link.matching(const {'DATA', 'TEXT'}))
        if (field.key == 'TEXT')
          field.text()
        else
          for (final text in field.all('TEXT')) text.text(),
    ].join('\n'),
    'url': link.one('_URL'),
    'note': notes(link),
    'media': objects(link),
  };
  for (final n in roots.where((e) => e.key == 'SOUR')) {
    for (final c in n.all('_CITN')) {
      atlas.citations.add({'id': newId(), ...citationData(c, sourceIds[n]!)});
    }
  }
  final citCache = <String, Map<String, String>>{};
  final inlineSources = <String, String>{};
  final knownSources = sourceIds.values.toSet();
  List<String> cites(_Tag n) {
    final ids = <String>[];
    for (final link in n.all('SOUR')) {
      final pointer = pointerPattern.hasMatch(link.value);
      final title = pointer ? link.value : link.text();
      final sid = pointer
          ? ptr(link.value)
          : inlineSources.putIfAbsent(title, newId);
      if (knownSources.add(sid)) {
        atlas.sources.add({
          'id': sid,
          'title': title,
          'archive': '',
          'ref': '',
        });
        if (pointer || !legacyText) out.warn('SOUR · ${link.value}');
      }
      final content = citationData(link, sid);
      // Only an explicit exchange ID proves that two occurrences are shared.
      // Split conflicting copies instead of letting the first overwrite them.
      final key = link.one('_ATLAS_CID').trim();
      final variants = key.isEmpty
          ? <String, String>{}
          : (citCache[key] ??= {});
      final id = variants.putIfAbsent(jsonEncode(content), () {
        if (variants.isNotEmpty) out.warn('_ATLAS_CID · $key');
        final id = newId();
        atlas.citations.add({'id': id, ...content});
        return id;
      });
      ids.add(id);
    }
    return ids;
  }

  (String, String) readDate(_Tag parent) {
    final d = parent.first('DATE');
    if (d == null) return ('', '');
    final phrase = d.one(rawVersion == '5.5.1' ? '_PHRASE' : 'PHRASE');
    final raw = d.text();
    if (!legacyText && raw.isEmpty) {
      final saved = d.first('_ATLAS_DATE');
      if (saved != null) {
        final date = saved.text(), wording = saved.one('PHRASE');
        // A different editor may have revised the standard PHRASE only.
        // In that case keep the visible text and report the stale extension.
        if (date.isNotEmpty && displayDate(date, wording) == phrase) {
          return (date, wording);
        }
        saved.used = false;
      }
    }
    return (
      rawVersion == '5.5.1' && phrase.isNotEmpty && raw == '($phrase)'
          ? ''
          : raw,
      phrase,
    );
  }

  final pedigrees = <String, Map<String, String>>{};
  final disproven = <String, Map<String, Set<String>>>{};
  for (final n in roots.where((e) => e.key == 'INDI')) {
    n.used = true;
    final names = n.all('NAME');
    final (given, surname, suffix) = _nameParts(names.firstOrNull);
    final rawSex = n.one('SEX').trim().toUpperCase();
    final p = Person(
      n.id.isEmpty ? newId() : n.id,
      given,
      surname,
      suffix: suffix,
      maiden: n.one('_MAIDEN'),
      note: notes(n),
      sex: const {'M', 'F', 'X', 'U'}.contains(rawSex) ? rawSex : 'U',
    );
    if (names.length > 1) out.warn('NAME × ${names.length} · ${n.id}');
    for (final t in n.sub.where((t) => eventTags.contains(t.key))) {
      t.used = true;
      final (date, phrase) = readDate(t);
      final e = event(t.key, date, t.one('PLAC'));
      if (phrase.isNotEmpty) e['datePhrase'] = phrase;
      e['citations'] = cites(t);
      e['classification'] = t.one('TYPE');
      e['detail'] = notes(t);
      final value = t.text();
      if (value == 'Y' && occurrenceEventTypes.contains(t.key)) {
        e['occurred'] = true;
      } else if (value.isNotEmpty) {
        e['value'] = value;
      }
      p.events.add(e);
    }
    final direct = cites(n);
    if (direct.isNotEmpty) {
      p.events.add({...event('EVEN', ''), 'citations': direct});
    }
    p.media.addAll(objects(n, person: p));
    atlas.people[p.id] = p;
    // A repeated link can carry the notes and pedigree on one occurrence
    // and the disproof on another. Keep the whole record for review.
    final childLinks = <_Tag, List<_Tag>>{};
    for (final f in n.all('FAMC')) {
      final family = resolve(f, 'FAM');
      if (family != null) (childLinks[family] ??= []).add(f);
    }
    for (final entry in childLinks.entries) {
      final family = entry.key, links = entry.value;
      final kinds = [
        for (final link in links)
          for (final tag in link.all('PEDI')) tag.text().trim().toLowerCase(),
      ];
      var rejected = false;
      for (final stat in links.expand((f) => f.all('STAT'))) {
        if (stat.text().trim().toUpperCase() == 'DISPROVEN') {
          rejected = true;
        } else {
          stat.used = false; // Keep reporting unsupported statuses.
        }
      }
      if (rejected) {
        final excluded = disproven[family.id] ??= {};
        excluded[p.id] = {
          if (kinds.isNotEmpty) 'PEDI · ${kinds.join(' / ')}',
          ...links.map(notes).where((note) => note.isNotEmpty),
        };
        continue;
      }
      final members = pedigrees[family.id] ??= {};
      members[p.id] = 'unknown';
      // Repeated PEDI fields can disagree within a single FAMC link too.
      for (final kind in kinds) {
        if (kind.isEmpty || kind == 'unknown') continue;
        final old = members[p.id]!;
        if (old != 'unknown' && old != kind) {
          members[p.id] = 'unknown';
          out.warn('FAMC/PEDI · ${p.id} → ${family.id} · $old / $kind');
          break;
        }
        members[p.id] = kind;
      }
    }
    for (final f in n.all('FAMS')) {
      final family = resolve(f, 'FAM');
      if (family != null &&
          !family.sub.any(
            (member) =>
                (member.key == 'HUSB' || member.key == 'WIFE') &&
                ptr(member.value) == p.id,
          )) {
        out.warn('FAMS · ${p.id} → ${f.value}');
      }
    }
  }
  final rejectedCouples = <(String, String, String)>[];
  for (final n in roots.where((e) => e.key == 'FAM')) {
    n.used = true;
    final famId = n.id.isEmpty ? newId() : n.id;
    Iterable<String> members(String role) sync* {
      for (final link in n.all(role)) {
        final id = ptr(link.value);
        if (id.isEmpty) {
          out.warn('FAM/$role → INDI · $famId · ${link.value}');
        } else {
          yield id;
        }
      }
    }

    // The writer uses the first position for HUSB when sex is unspecified.
    // Preserve this order regardless of the order of the fields in the file.
    final listed = {...members('HUSB'), ...members('WIFE')};
    final children = {
      for (final id in members('CHIL')) id: 'unknown',
      ...?(pedigrees[n.id]),
    };
    // Exclude the link after merging both directions so neither CHIL nor
    // a repeated FAMC can turn a rejected claim into a real relationship.
    final excluded = disproven[famId];
    if (excluded != null) {
      for (final entry in excluded.entries) {
        final child = entry.key;
        children.remove(child);
        out.warn('FAMC/STAT DISPROVEN · $child → $famId');
        atlas.journal.add({
          'id': newId(),
          'title': 'Vyvrácená vazba na rodinu / Disproven family link',
          'note': [
            'GEDCOM · $famId · FAMC/STAT DISPROVEN',
            'CHIL · ${atlas.people[child]!.pickerLabel} (@$child@)',
            for (final id in listed)
              '${atlas.people[id]?.pickerLabel ?? id} (@$id@)',
            ...entry.value,
          ].join('\n'),
          'date': '',
          'status': 'pending',
        });
      }
    }
    for (final id in [...listed, ...children.keys]) {
      if (!atlas.people.containsKey(id)) out.warn('Missing INDI · $id');
    }
    final ids = listed.where(atlas.people.containsKey).toList();
    children.removeWhere((id, _) => !atlas.people.containsKey(id));
    for (final id in ids.where(children.containsKey).toList()) {
      out.warn('FAM cycle · $id');
      children.remove(id);
    }
    final marr = n.first('MARR');
    final (date, phrase) = marr == null ? ('', '') : readDate(marr);
    final siblingMarker = n.one('_ATLAS_SIBLINGS') == 'Y';
    final siblings =
        siblingMarker && ids.isEmpty && children.length >= 2 && marr == null;
    if (siblingMarker && !siblings) out.warn('_ATLAS_SIBLINGS · $famId');
    if (listed.length > 2) {
      // Repeated spouse fields cannot identify a pair. Preserve every
      // parent-child link without inventing a partnership, even on reload.
      out.warn('FAM/parents > 2 · $famId');
      if (children.isEmpty) {
        final label = displayDate(date, phrase);
        atlas.journal.add({
          'id': newId(),
          'title': [
            'Neurčený svazek / Ambiguous union',
            if (label.isNotEmpty) label,
          ].join(' · '),
          'note': [
            'GEDCOM · $famId',
            for (final id in listed)
              '${atlas.people[id]?.pickerLabel ?? id} (@$id@)',
          ].join('\n'),
          'date': '',
          'status': 'pending',
        });
        continue;
      }
      for (final parent in ids) {
        atlas.families.add(
          Family(
            newId(),
            [parent],
            children: Map.of(children),
            separateParentage: true,
          ),
        );
      }
      // The marriage is known for this family, but its spouses are not.
      if (date.isEmpty &&
          phrase.isEmpty &&
          marr?.value != 'Y' &&
          ids.isNotEmpty) {
        continue;
      }
      ids.clear();
    }
    if (ids.isEmpty &&
        children.isEmpty &&
        (date.isNotEmpty || phrase.isNotEmpty || marr?.value == 'Y')) {
      // No person card can show this union. Preserve the unresolved links
      // alongside the date for review, just as for Strom imports.
      final label = displayDate(date, phrase);
      out.warn('GEDCOM · Neurčený svazek / Unidentified union · $famId');
      atlas.journal.add({
        'id': newId(),
        'title': label.isEmpty
            ? 'Sňatek bez uvedeného data / Undated marriage'
            : 'Sňatek / Marriage · $label',
        'note': [
          'GEDCOM · $famId',
          for (final tag in n.matching(const {'HUSB', 'WIFE', 'CHIL'}))
            '${tag.key} · ${tag.value}',
        ].join('\n'),
        'date': '',
        'status': 'pending',
      });
      continue;
    }
    if (excluded != null && ids.length == 2) {
      for (final child in excluded.keys) {
        rejectedCouples.add((child, ids.first, ids.last));
      }
    }
    final family = Family(
      famId,
      ids,
      children: children,
      date: date,
      datePhrase: phrase,
      marriageAffirmed: marr?.value == 'Y',
      unnamedParents: ids.isEmpty && !siblings,
      separateParentage: n.one('_ATLAS_SEPARATE') == 'Y',
    );
    if (excluded == null || !family.emptyLink) atlas.families.add(family);
  }
  if (rejectedCouples.isNotEmpty) {
    _keepParentLinksSeparate(atlas, rejectedCouples);
  }
  // Files in the research library may have no person or citation yet.
  for (final n in roots.where(
    (e) => !e.used && (e.key == 'OBJE' || e.key == '_ATLAS_MEDIA'),
  )) {
    objects(n, standalone: true);
  }
  void inspect(_Tag n, String parent) {
    if (!n.used) {
      out.warn('$parent/${n.key}');
      return;
    }
    for (final child in n.sub) {
      inspect(child, '$parent/${n.key}');
    }
  }

  for (final n in roots.where(
    (e) => !{'HEAD', 'TRLR', 'SUBM'}.contains(e.key),
  )) {
    inspect(n, '');
  }
  atlas.validate();
  if (atlas.hasAncestryCycle()) out.warn('Cyklus předků / Ancestry cycle');
  return out;
}

// On open, Atlas can infer membership of a couple's family from two
// single-parent links. Keep those links independent if the file explicitly
// rules out this particular union. Other children can still be reconciled.
void _keepParentLinksSeparate(
  Atlas atlas,
  List<(String, String, String)> rejectedCouples,
) {
  final singles = <(String, String), List<Family>>{};
  for (final f in atlas.families) {
    if (f.parents.length != 1 || f.hasMarriage || f.separateParentage) continue;
    for (final child in f.children.keys) {
      (singles[(child, f.parents.single)] ??= []).add(f);
    }
  }
  final separate = <Family, Set<String>>{};
  for (final (child, a, b) in rejectedCouples) {
    final left = singles[(child, a)], right = singles[(child, b)];
    if (left == null || right == null) continue;
    for (final f in left.followedBy(right)) {
      (separate[f] ??= {}).add(child);
    }
  }
  for (final entry in separate.entries) {
    final f = entry.key;
    if (entry.value.length == f.children.length) {
      f.separateParentage = true;
    } else {
      atlas.families.add(
        Family(
          newId(),
          [f.parents.single],
          children: {for (final id in entry.value) id: f.children.remove(id)!},
          separateParentage: true,
        ),
      );
    }
  }
}

Transfer _strom(Json j, String file) {
  if (j['kind'] == 'strom-showcase' && j['tree']?['format'] == 'ged') {
    final result = readExchange(
      Uint8List.fromList(utf8.encode(j['tree']['text'])),
      file.replaceAll('.json', '.ged'),
    );
    result.atlas.title = j['name'] ?? file;
    final wrapped = Transfer(result.atlas, 'Strom Showcase ${j['appVersion']}')
      ..blobs.addAll(result.blobs)
      ..warnings.addAll(result.warnings);
    if (j['research'] != null) wrapped.warn('research');
    return wrapped;
  }
  if (j['version'] != 11 || j['persons'] is! Map || j['partnerships'] is! Map) {
    throw const FormatException('Strom JSON v11');
  }
  final a = Atlas(j['name'] ?? file), r = Transfer(a, 'Strom JSON v11');
  void extra(Json row, Set<String> keys, String prefix) {
    for (final k in row.keys.where((k) => !keys.contains(k))) {
      r.warn('$prefix/$k');
    }
  }

  final personIds = <String, String>{};
  for (final item in (j['persons'] as Map).entries) {
    final row = item.value as Json;
    final key = item.key as String;
    final rawId = row['id']?.toString() ?? '';
    final id = rawId.isNotEmpty
        ? rawId
        : key.isNotEmpty
        ? key
        : newId();
    if (a.people.containsKey(id)) {
      throw FormatException('Duplicitní ID osoby / Duplicate person ID: $id');
    }
    personIds[key] = id;
    final p = Person(
      id,
      row['firstName'] ?? '',
      row['lastName'] ?? '',
      maiden: row['maidenName'] ?? '',
      sex: ({'male': 'M', 'female': 'F'})[row['gender']] ?? 'U',
      note: row['notes'] ?? '',
    );
    for (final pair in {'birth': 'BIRT', 'death': 'DEAT'}.entries) {
      final date = (row['${pair.key}Date'] as String? ?? '').trim();
      final place = (row['${pair.key}Place'] as String? ?? '').trim();
      if (date.isNotEmpty || place.isNotEmpty) {
        p.events.add(event(pair.value, date, place));
      }
    }
    for (final e in records(row['events'])) {
      p.events.add({
        ...event('EVEN', e['date'] ?? '', e['place'] ?? ''),
        'classification': e['type'] ?? '',
      });
      extra(e, {'id', 'type', 'date', 'place'}, 'event');
    }
    if (row['photo'] is String) {
      try {
        final photo = UriData.parse(row['photo']);
        var name = (row['photoOriginalName'] as String? ?? '').trim();
        if (name.isEmpty) name = 'photo';
        if (_mediaExtension(name, '').isEmpty) {
          final suffix = _mediaExtension('', photo.mimeType);
          if (suffix.isNotEmpty) name = '$name.$suffix';
        }
        final id = r.attach(name, photo.contentAsBytes());
        p.media.add(id);
        if (photo.mimeType.startsWith('image/')) p.portraitId = id;
      } catch (_) {
        r.warn('photo · ${p.id}');
      }
    }
    a.people[p.id] = p;
    extra(row, {
      'id',
      'firstName',
      'lastName',
      'maidenName',
      'gender',
      'notes',
      'parentIds',
      'childIds',
      'partnerships',
      'birthDate',
      'birthPlace',
      'deathDate',
      'deathPlace',
      'photo',
      'photoOriginalName',
      'events',
    }, 'person');
  }
  final seenFamilies = <String>{};
  String personRef(Object? value) {
    if (value is! String && value is! int) {
      throw const FormatException('Strom · Invalid person ID');
    }
    final id = value.toString(), byKey = personIds[id];
    if (byKey != null && id != byKey && a.people.containsKey(id)) {
      throw FormatException(
        'Strom · Nejednoznačné ID osoby / Ambiguous person ID · $id',
      );
    }
    return byKey ?? id;
  }

  List<String> personRefs(Object? values) {
    if (values == null) return [];
    if (values is! List) {
      throw const FormatException('Strom · Invalid list of person IDs');
    }
    return values.map(personRef).toList();
  }

  final listedParents = <String, Set<String>>{};
  for (final value in (j['partnerships'] as Map).values) {
    final row = value as Json;
    final rawFid = row['id']?.toString() ?? '';
    final fid = rawFid.isNotEmpty && seenFamilies.add(rawFid)
        ? rawFid
        : newId();
    seenFamilies.add(fid);
    final ps = {
      for (final id in [row['person1Id'], row['person2Id']])
        if (id != null && id != '') personRef(id),
    }.toList();
    final rawChildren = personRefs(row['childIds']);
    for (final id in [...ps, ...rawChildren]) {
      if (!a.people.containsKey(id)) r.warn('Missing person · $id');
    }
    ps.removeWhere((id) => !a.people.containsKey(id));
    final children = <String, String>{};
    for (final id in rawChildren.where(a.people.containsKey)) {
      if (ps.contains(id)) {
        r.warn('Strom · $id → $id');
        continue;
      }
      children[id] = 'birth';
      (listedParents[id] ??= {}).addAll(ps);
    }
    final date = (row['marriageDate'] as String? ?? '').trim();
    if (ps.isEmpty && children.isEmpty && date.isNotEmpty) {
      // There is no profile from which to open this record.
      r.warn('Strom · Neurčený svazek / Unidentified union · $fid');
      a.journal.add({
        'id': newId(),
        'title': 'Sňatek / Marriage · $date',
        'note': [
          'Strom · $fid',
          for (final field in ['person1Id', 'person2Id', 'childIds'])
            if (row[field] != null) '$field · ${row[field]}',
        ].join('\n'),
        'date': '',
        'status': 'pending',
      });
    } else if (ps.isNotEmpty || children.isNotEmpty) {
      a.families.add(
        Family(
          fid,
          ps,
          date: date,
          children: children,
          unnamedParents: ps.isEmpty,
        ),
      );
    }
    extra(row, {
      'id',
      'person1Id',
      'person2Id',
      'marriageDate',
      'childIds',
    }, 'partnership');
  }
  final parents = <String, Set<String>>{};
  for (final item in (j['persons'] as Map).entries) {
    final row = item.value as Json;
    final personId = personIds[item.key]!;
    for (final pid in personRefs(row['parentIds'])) {
      if (!a.people.containsKey(pid)) {
        r.warn('Missing person · $pid');
      } else if (pid == personId) {
        r.warn('Strom · $pid → $pid');
      } else {
        (parents[personId] ??= {}).add(pid);
      }
    }
    for (final c in personRefs(row['childIds'])) {
      if (!a.people.containsKey(c)) {
        r.warn('Missing person · $c');
      } else if (c == personId) {
        r.warn('Strom · $c → $c');
      } else {
        (parents[c] ??= {}).add(personId);
      }
    }
  }
  void attachMissingParents(String child, Set<String> group) {
    final candidates = a
        .familiesWithParents(group)
        .where((f) => !f.separateParentage)
        .toList();
    final existing = candidates.singleOrNull;
    if (candidates.length > 1 ||
        (group.length == 1 && existing?.hasMarriage == true)) {
      r.warn(
        'Neurčený svazek / Ambiguous union · $child · ${candidates.map((f) => f.id).join(", ")}',
      );
      for (final parent in group) {
        a.families.add(
          Family(
            newId(),
            [parent],
            children: {child: 'birth'},
            separateParentage: true,
          ),
        );
      }
      return;
    }
    final f = existing ?? Family(newId(), group.toList());
    if (existing == null) a.families.add(f);
    f.children[child] = 'birth';
  }

  for (final e in parents.entries) {
    // Both representations count. Pairing two remaining names is unsafe
    // when a partnership already supplies a third parent for this child.
    final listed = listedParents[e.key] ?? const <String>{};
    final missing = e.value.difference(listed);
    if (missing.isEmpty) continue;
    if (listed.length + missing.length <= 2) {
      attachMissingParents(e.key, missing);
    } else {
      r.warn('parents > 2 · ${e.key}');
      for (final pid in missing) {
        attachMissingParents(e.key, {pid});
      }
    }
  }
  extra(j, {'name', 'version', 'persons', 'partnerships'}, 'root');
  a.validate();
  if (a.hasAncestryCycle()) r.warn('Cyklus předků / Ancestry cycle');
  return r;
}

Uint8List writeGed(
  Atlas a, {
  bool v7 = true,
  bool bundle = false,
  int maxBundleBytes = _maxGedZipBytes,
  required Uint8List Function(String) bytes,
}) {
  final lines = <String>[], zip = Archive();
  var total = 0;
  void include(String path, Uint8List content) {
    total = _gedZipSize(total, content.length, maxBundleBytes);
    zip.addFile(ArchiveFile.bytes(path, content));
  }

  const month =
      r'(?:JAN|FEB|MAR|APR|MAY|JUN|JUL|AUG|SEP|OCT|NOV|DEC|VEND|BRUM|FRIM|NIVO|PLUV|VENT|GERM|FLOR|PRAI|MESS|THER|FRUC|COMP|TSH|CSH|KSL|TVT|SHV|ADR|ADS|NSN|IYR|SVN|TMZ|AAV|ELL|_[A-Z0-9_]+)';
  const day = '(?:(?:[0-9]{1,2} )?$month )?';
  const dateValue =
      '(?:(?:GREGORIAN|JULIAN|FRENCH_R|HEBREW|_[A-Z0-9_]+) )?$day[0-9]+(?: (?:BCE|_[A-Z0-9_]+))?';
  final gedDatePattern = RegExp(
    '^(?:(?:(?:ABT|BEF|AFT|CAL|EST|TO) )?$dateValue|BET $dateValue AND $dateValue|FROM $dateValue(?: TO $dateValue)?)\$',
  );
  void put(int level, String tag, [String value = '']) {
    final parts = value
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .split('\n');
    String escape(String s) {
      if (v7) return s.startsWith('@') ? '@$s' : s;
      if (tag == 'DATE' && s.startsWith('@#D')) {
        final end = s.indexOf('@', 3);
        if (end > 3) {
          return s.substring(0, end + 1) +
              s.substring(end + 1).replaceAll('@', '@@');
        }
      }
      return s.replaceAll('@', '@@');
    }

    for (final (index, part) in parts.indexed) {
      var prefix = index == 0 ? '$level $tag' : '${level + 1} CONT';
      if (part.isEmpty || v7) {
        lines.add(part.isEmpty ? prefix : '$prefix ${escape(part)}');
        continue;
      }
      // CONC is a sibling of CONT. Keep Unicode scalars and escaped @@ pairs
      // intact across physical lines, including a one-character LF terminator.
      final escaped = escape(part);
      if (prefix.length + 2 + escaped.length <= 255) {
        lines.add('$prefix $escaped');
        continue;
      }
      final tokens = RegExp(
        r'@@|.',
        unicode: true,
        dotAll: true,
      ).allMatches(escaped).map((m) => m[0]!).toList();
      var start = 0;
      while (start < tokens.length) {
        var end = start, count = prefix.length + 2;
        var insideWord = start, afterWord = start;
        while (end < tokens.length) {
          final width = tokens[end] == '@@' ? 2 : 1;
          if (count + width > 255) break;
          count += width;
          end++;
          if (tokens[end - 1] != ' ') {
            afterWord = end;
            if (end < tokens.length && tokens[end] != ' ') insideWord = end;
          }
        }
        if (end < tokens.length) {
          if (insideWord > start) {
            end = insideWord;
          } else if (afterWord > start) {
            end = afterWord;
          }
        }
        lines.add('$prefix ${tokens.getRange(start, end).join()}');
        start = end;
        prefix = '${level + 1} CONC';
      }
    }
  }

  void putDate(int level, String date, String phrase) {
    if (date.isEmpty && phrase.isEmpty) return;
    if (v7 && date.isNotEmpty && !gedDatePattern.hasMatch(date)) {
      // Keep localized dates legible to other readers, but also save the
      // original fields so Atlas never has to guess a split at a separator.
      put(level, 'DATE');
      put(level + 1, 'PHRASE', displayDate(date, phrase));
      put(level + 1, '_ATLAS_DATE', date);
      if (phrase.isNotEmpty) put(level + 2, 'PHRASE', phrase);
    } else if (phrase.isNotEmpty) {
      put(level, 'DATE', !v7 && date.isEmpty ? '($phrase)' : date);
      put(level + 1, v7 ? 'PHRASE' : '_PHRASE', phrase);
    } else {
      put(level, 'DATE', date);
    }
  }

  final ids = <String, String>{},
      fs = <String, String>{},
      ss = <String, String>{},
      ms = <String, String>{};
  for (final id in a.people.keys) {
    ids[id] = '@I${ids.length + 1}@';
  }
  for (final f in a.families) {
    fs[f.id] = '@F${fs.length + 1}@';
  }
  for (final s in a.sources) {
    ss[s['id']] = '@S${ss.length + 1}@';
  }
  for (final m in a.media) {
    ms[m['id']] = '@M${ms.length + 1}@';
  }
  String extension(String name) {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot + 1).toLowerCase() : '';
  }

  const legacyFormats = {
    'bmp': 'bmp',
    'gif': 'gif',
    'jpg': 'jpg',
    'jpeg': 'jpg',
    'ole': 'ole',
    'pcx': 'pcx',
    'tif': 'tif',
    'tiff': 'tif',
    'wav': 'wav',
  };
  final mediaTags = {
    for (final m in a.media)
      m['id']: v7 || legacyFormats.containsKey(extension(m['name']))
          ? 'OBJE'
          : '_ATLAS_MEDIA',
  };
  void ref(int level, String tag, String pointer) =>
      lines.add('$level $tag $pointer');
  put(0, 'HEAD');
  if (v7) {
    put(1, 'GEDC');
    put(2, 'VERS', '7.0');
  }
  put(1, 'SOUR', 'FAMILY_ATLAS');
  put(2, 'VERS', appVersion);
  if (!v7) ref(1, 'SUBM', '@U1@');
  if (!v7) {
    put(1, 'GEDC');
    put(2, 'VERS', '5.5.1');
    put(2, 'FORM', 'LINEAGE-LINKED');
    put(1, 'CHAR', 'UTF-8');
  }
  if (v7) {
    put(1, 'SCHMA');
    put(2, 'TAG', '_MAIDEN urn:family-atlas:maiden');
    put(2, 'TAG', '_URL urn:family-atlas:url');
    put(2, 'TAG', '_REF urn:family-atlas:reference');
    put(2, 'TAG', '_CITN urn:family-atlas:catalogue-citation');
    put(2, 'TAG', '_ATLAS_CID urn:family-atlas:citation-id');
    if (a.people.values.any((p) => p.portraitId != null)) {
      put(2, 'TAG', '_ATLAS_PORTRAIT urn:family-atlas:portrait');
      if (a.people.values.any((p) => p.portraitCrop != null)) {
        put(2, 'TAG', '_ATLAS_CROP urn:family-atlas:portrait-crop');
      }
    }
    put(2, 'TAG', '_ATLAS_DATE urn:family-atlas:original-date');
    put(2, 'TAG', '_ATLAS_SEPARATE urn:family-atlas:separate-parentage');
    put(2, 'TAG', '_ATLAS_SIBLINGS urn:family-atlas:siblings');
  }
  final citations = {for (final c in a.citations) c['id']: c};
  final linkedCitations = <String, String>{};
  void citationDetails(int level, Json c) {
    if ((c['page'] ?? '') != '') put(level, 'PAGE', c['page']);
    if ((c['text'] ?? '') != '') {
      put(level, 'DATA');
      put(level + 1, 'TEXT', c['text']);
    }
    if ((c['note'] ?? '') != '') put(level, 'NOTE', c['note']);
    if ((c['url'] ?? '') != '') put(level, '_URL', c['url']);
    for (final m in strings(c['media'])) {
      ref(level, mediaTags[m]!, ms[m]!);
    }
  }

  final membership = <String, List<(String, Family)>>{};
  for (final f in a.families) {
    for (final id in f.parents) {
      (membership[id] ??= []).add(('FAMS', f));
    }
    for (final id in f.children.keys) {
      (membership[id] ??= []).add(('FAMC', f));
    }
  }
  String cleanNamePart(String s) => s.replaceAll('/', '⁄').trim();
  for (final p in a.people.values) {
    lines.add('0 ${ids[p.id]} INDI');
    put(
      1,
      'NAME',
      [
        if (p.given.trim().isNotEmpty) cleanNamePart(p.given),
        '/${cleanNamePart(p.surname)}/',
        if (p.suffix.trim().isNotEmpty) cleanNamePart(p.suffix),
      ].join(' '),
    );
    if (p.sex.isNotEmpty) put(1, 'SEX', p.sex);
    if (p.maiden.isNotEmpty) put(1, '_MAIDEN', p.maiden);
    if (p.note.isNotEmpty) put(1, 'NOTE', p.note);
    for (final e in p.events) {
      final tag = eventTags.contains(e['type']) ? e['type'] as String : 'EVEN';
      put(1, tag, e['value'] ?? (e['occurred'] == true ? 'Y' : ''));
      final detail = (e['detail'] ?? '') as String;
      // Old records do not distinguish a label from a note. Keep the text
      // as recorded instead of inferring a classification from its length.
      final classification = e['classification'] as String? ?? '';
      if (classification.isNotEmpty || (v7 && tag == 'EVEN')) {
        put(2, 'TYPE', classification.isEmpty ? 'Event' : classification);
      }
      if (detail.isNotEmpty) put(2, 'NOTE', detail);
      putDate(2, e['date'] as String, e['datePhrase'] ?? '');
      if ((e['place'] ?? '') != '') put(2, 'PLAC', e['place']);
      for (final id in strings(e['citations'])) {
        final c = citations[id]!;
        ref(2, 'SOUR', ss[c['source']]!);
        citationDetails(3, c);
        put(
          3,
          '_ATLAS_CID',
          linkedCitations[id] ??= 'C${linkedCitations.length + 1}',
        );
      }
    }
    for (final m in p.media) {
      ref(1, mediaTags[m]!, ms[m]!);
      if (m == p.portraitId) {
        put(2, '_ATLAS_PORTRAIT', 'Y');
        if (p.portraitCrop case final crop?) {
          put(3, '_ATLAS_CROP', '${crop.x} ${crop.y} ${crop.zoom}');
        }
      }
    }
    for (final (k, f) in membership[p.id] ?? <(String, Family)>[]) {
      ref(1, k, fs[f.id]!);
      if (k == 'FAMC') {
        final kind = f.children[p.id]!;
        if (kind != 'unknown') put(2, 'PEDI', v7 ? kind.toUpperCase() : kind);
      }
    }
  }
  for (final f in a.families) {
    lines.add('0 ${fs[f.id]} FAM');
    final ps = f.parents.toList();
    if (ps.length == 2 &&
        a.people[ps.first]?.sex == 'F' &&
        a.people[ps.last]?.sex != 'F') {
      ps.setAll(0, ps.reversed.toList());
    }
    for (var i = 0; i < ps.length; i++) {
      ref(
        1,
        i == 1 || (ps.length == 1 && a.people[ps[i]]?.sex == 'F')
            ? 'WIFE'
            : 'HUSB',
        ids[ps[i]]!,
      );
    }
    if (f.hasMarriage) {
      put(1, 'MARR', f.marriageAffirmed ? 'Y' : '');
      putDate(2, f.date, f.datePhrase);
    }
    for (final c in f.children.keys) {
      ref(1, 'CHIL', ids[c]!);
    }
    if (f.separateParentage) put(1, '_ATLAS_SEPARATE', 'Y');
    if (f.siblingGroup) put(1, '_ATLAS_SIBLINGS', 'Y');
  }
  final repos = <String, String>{};
  for (final source in a.sources) {
    final name = source['archive'] as String? ?? '';
    if (name.isNotEmpty) {
      repos.putIfAbsent(name, () => '@R${repos.length + 1}@');
    }
  }
  for (final e in repos.entries) {
    lines.add('0 ${e.value} REPO');
    put(1, 'NAME', e.key);
  }
  final standalone = <String, List<Json>>{};
  for (final c in a.citations.where(
    (c) => !linkedCitations.containsKey(c['id']),
  )) {
    (standalone[c['source']] ??= []).add(c);
  }
  for (final s in a.sources) {
    lines.add('0 ${ss[s['id']]} SOUR');
    if ((s['title'] ?? '') != '') put(1, 'TITL', s['title']);
    if ((s['author'] ?? '') != '') put(1, 'AUTH', s['author']);
    if ((s['abbr'] ?? '') != '') put(1, 'ABBR', s['abbr']);
    if (repos.containsKey(s['archive'])) {
      ref(1, 'REPO', repos[s['archive']]!);
      if ((s['ref'] ?? '') != '') put(2, 'CALN', s['ref']);
    } else if ((s['ref'] ?? '') != '') {
      put(1, '_REF', s['ref']);
    }
    for (final mid in strings(s['media'])) {
      ref(1, mediaTags[mid]!, ms[mid]!);
    }
    for (final c in standalone[s['id']] ?? const <Json>[]) {
      put(1, '_CITN');
      citationDetails(2, c);
    }
  }
  final usedFiles = <String>{};
  final bundledFiles = <(String, String), String>{};
  for (final m in a.media) {
    final base = safeName(m['name']);
    final ext = extension(base);
    final prefix = ms[m['id']]!.replaceAll('@', '');
    var filePart = bundle ? '$prefix-$base' : base;
    while (!usedFiles.add(filePart.toLowerCase())) {
      filePart = '$prefix-$filePart';
    }
    final path = 'media/$filePart';
    var filename = path;
    if (bundle) {
      // Separate records keep their own titles and captions. Do not pack the
      // same content repeatedly or give one format another format's suffix.
      final hash = m['hash'] as String;
      filename = bundledFiles.putIfAbsent((hash, extension(filePart)), () {
        final content = bytes(hash);
        if (sha256.convert(content).toString() != hash) {
          throw FormatException(
            'Poškozená příloha / Damaged attachment · $base',
          );
        }
        include(path, content);
        return path;
      });
    }
    final tag = mediaTags[m['id']]!;
    lines.add('0 ${ms[m['id']]} $tag');
    put(
      1,
      tag == 'OBJE' ? 'FILE' : '_FILE',
      v7 ? filename.split('/').map(Uri.encodeComponent).join('/') : filename,
    );
    if (tag == 'OBJE') {
      put(
        2,
        'FORM',
        v7
            ? ({
                    'png': 'image/png',
                    'jpg': 'image/jpeg',
                    'jpeg': 'image/jpeg',
                    'gif': 'image/gif',
                    'webp': 'image/webp',
                    'bmp': 'image/bmp',
                    'tif': 'image/tiff',
                    'tiff': 'image/tiff',
                    'wav': 'audio/wav',
                    'pdf': 'application/pdf',
                    'txt': 'text/plain',
                    'md': 'text/markdown',
                    'markdown': 'text/markdown',
                  })[ext] ??
                  'application/octet-stream'
            : legacyFormats[ext]!,
      );
    }
    put(2, 'TITL', m['name']);
    if ((m['caption'] ?? '') != '') put(1, 'NOTE', m['caption']);
  }
  if (!v7) {
    lines.add('0 @U1@ SUBM');
    put(1, 'NAME', 'Family Atlas');
  }
  put(0, 'TRLR');
  final data = Uint8List.fromList(utf8.encode('${lines.join('\n')}\n'));
  if (!bundle) return data;
  include('gedcom.ged', data);
  return ZipEncoder().encodeBytes(zip);
}
