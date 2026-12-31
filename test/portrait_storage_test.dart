import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

const PortraitCrop _framing = (x: 0.25, y: 1.0, zoom: 2.5);

Transfer _project() {
  final input = Transfer(Atlas('Test'), 'test');
  final scan = input.attach('scan.jpg', [0, 1]);
  final photo = input.attach('portrait.png', [2, 3]);
  input.atlas.people['a'] = Person(
    'a',
    'Anna',
    'Test',
    media: [scan, photo],
    portraitId: photo,
    portraitCrop: _framing,
  );
  input.atlas.people['b'] = Person('b', 'Boris', 'Test', media: [photo]);
  return input;
}

void main() {
  test('Initials retain combining accents and ignore leading whitespace', () {
    expect(
      Person('a', 'C\u030Cenek', 'R\u030Ci\u0301ha').initials,
      'C\u030CR\u030C',
    );
    expect(Person('b', '  Anna ', '   ').initials, 'A');
    expect(Person('c', '   ', '').initials, isEmpty);
  });

  test('A profile without a portrait keeps its previous representation', () {
    final atlas = Atlas('Test')..people['a'] = Person('a', 'Anna', '');
    final original = atlas.toJson();
    expect(original['version'], 1);
    expect(atlas.people['a']!.toJson().containsKey('portraitId'), isFalse);
    expect(atlas.people['a']!.toJson().containsKey('portraitCrop'), isFalse);
    expect(Atlas.read(original).toJson(), original);
  });

  test('Draft, save and .atlas restore keep the portrait and its crop', () {
    final dir = Directory.systemTemp.createTempSync('atlas-portrait-');
    final vault = Vault(dir);
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    final input = _project();
    final id = vault.create(input);
    final loaded = vault.open(id);
    final draft = Atlas.read(jsonDecode(jsonEncode(loaded.toJson())))
      ..revision = loaded.revision
      ..projectIdentity = loaded.projectIdentity;
    draft.people['a']!.given = 'Ana';
    vault.save(draft);
    final restored = vault.inspectBackup(vault.backup());
    expect(restored.blobs, input.blobs);
    for (final a in [vault.open(id), vault.open(vault.create(restored))]) {
      final owner = a.people['a']!;
      expect(owner.given, 'Ana');
      expect(owner.portraitId, owner.media.last);
      expect(owner.portraitCrop, _framing);
      expect(a.people['b']!.portraitId, isNull);
      expect(a.media, hasLength(2));
    }
  });

  test('Changing, unassigning or deleting a shared photo clears the appropriate crop', () {
    final atlas = _project().atlas;
    final a = atlas.people['a']!, b = atlas.people['b']!;
    final photo = a.portraitId!;
    a.portraitId = photo;
    expect(a.portraitCrop, _framing);
    a.portraitId = a.media.first;
    expect(a.portraitCrop, isNull);
    a.portraitId = null;
    expect(a.media, hasLength(2));
    for (final p in [a, b]) {
      p.portraitId = photo;
      p.portraitCrop = _framing;
    }
    atlas.setMediaPeople(photo, {'b'});
    expect(a.portraitId, isNull);
    expect(a.portraitCrop, isNull);
    expect(b.portraitId, photo);
    expect(b.portraitCrop, _framing);
    atlas.deleteMedia(photo);
    expect(b.portraitId, isNull);
    expect(b.portraitCrop, isNull);
    expect(b.media, isEmpty);
    expect(atlas.media.single['name'], 'scan.jpg');
    atlas.validate();
  });

  test('Reject an unlinked portrait or invalid framing before saving', () {
    final atlas = _project().atlas;
    final a = atlas.people['a']!;
    final b = atlas.people['b']!;
    b.portraitId = a.media.first;
    expect(atlas.validate, throwsFormatException);
    b.portraitId = null;
    b.portraitCrop = _framing;
    expect(atlas.validate, throwsFormatException);
    b.portraitCrop = null;
    for (final crop in const <PortraitCrop>[
      (x: 0.0, y: 0.0, zoom: 0.9),
      (x: 0.0, y: 0.0, zoom: 5.1),
      (x: 1.01, y: 0.0, zoom: 1.0),
      (x: 0.0, y: -0.1, zoom: 1.0),
      (x: double.nan, y: 0.5, zoom: 1.0),
    ]) {
      a.portraitCrop = crop;
      expect(atlas.validate, throwsFormatException);
    }
    a.portraitCrop = (x: 0, y: 1, zoom: 5);
    atlas.validate();
    final json = a.toJson();
    json['portraitCrop'] = {'x': 0, 'y': 1, 'zoom': 5};
    expect(Person.read(json).portraitCrop, a.portraitCrop);
    json['portraitCrop'] = {'x': 'no'};
    expect(() => Person.read(json), throwsFormatException);
  });

  test('Missing or invalid GEDCOM framing leaves the portrait usable', () {
    for (final frame in [
      null,
      '',
      '0.5 0.5',
      'NaN 0 1',
      '0 1 Infinity',
      '-0.1 0 1',
      '0 1.1 1',
      '0 0 5.1',
      '0 0 2\n3 _ATLAS_CROP 1 1 3',
    ]) {
      final cropLine = frame == null ? '' : '3 _ATLAS_CROP $frame\n';
      final copy = readExchange(
        utf8.encode(
          '0 HEAD\n1 GEDC\n2 VERS 7.0\n0 @I@ INDI\n'
          '1 OBJE @A@\n2 _ATLAS_PORTRAIT Y\n'
          '${cropLine}0 @A@ OBJE\n1 FILE portrait.png\n0 TRLR\n',
        ),
        'family.ged',
        sidecars: {'portrait.png': utf8.encode('photo')},
      );
      final person = copy.atlas.people.values.single;
      expect(person.portraitId, person.media.single);
      expect(person.portraitCrop, isNull);
      expect(copy.warnings, {if (frame != null) '_ATLAS_CROP · I': 1});
    }
  });

  for (final format in ['5.5.1', '7', 'GEDZIP']) {
    test(
      '$format keeps portraits on the individual link, not the shared file',
      () {
        final input = _project();
        final shared = input.atlas.people['a']!.portraitId!;
        const PortraitCrop otherFrame = (x: 1, y: 0, zoom: 5);
        input.atlas.people['c'] = Person(
          'c',
          'Cyril',
          'Test',
          media: [shared],
          portraitId: shared,
          portraitCrop: otherFrame,
        );
        final bundled = format == 'GEDZIP';
        final bytes = writeGed(
          input.atlas,
          v7: format != '5.5.1',
          bundle: bundled,
          bytes: (hash) => input.blobs[hash]!,
        );
        final copy = readExchange(
          bytes,
          bundled ? 'family.gdz' : 'family.ged',
          sidecars: {
            if (!bundled)
              for (final m in input.atlas.media)
                "media/${m['name']}": input.blobs[m['hash']]!,
          },
        );
        expect(copy.warnings, isEmpty);
        final a = copy.atlas.people.values.first;
        final b = copy.atlas.people.values.elementAt(1);
        final c = copy.atlas.people.values.last;
        expect(a.portraitCrop, _framing);
        expect(b.portraitCrop, isNull);
        expect(c.portraitId, a.portraitId);
        expect(c.portraitCrop, otherFrame);
        expect(a.portraitId, a.media.last);
        expect(a.media, hasLength(2));
        expect(a.portraitId, b.media.single);
        expect(b.portraitId, isNull);
        expect(copy.atlas.media.last['name'], 'portrait.png');
        if (!bundled) {
          final missing = readExchange(bytes, 'family.ged');
          expect(missing.warnings, isNotEmpty);
          expect(missing.atlas.people.values.first.portraitId, isNull);
          expect(missing.atlas.people.values.first.portraitCrop, isNull);
        }
      },
    );
  }
}
