import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
);
final _image = find.byKey(const ValueKey('profile-portrait-image'));

class _PortraitVault extends Vault {
  _PortraitVault(super.root);
  int reads = 0;

  @override
  Future<Uint8List> portraitBytes(String hash) {
    reads++;
    return super.portraitBytes(hash);
  }
}

class _PhotoPicker extends FilePicker {
  FileType? requested;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    requested = type;
    return FilePickerResult([
      PlatformFile(name: 'Anna.png', size: _png.length, bytes: _png),
    ]);
  }
}

Future<void> _tap(WidgetTester t, Finder action) async {
  await t.tap(action.hitTestable());
  await t.pumpAndSettle();
}

// Native image decoding runs outside the widget test's simulated clock.
Future<void> _waitFor(WidgetTester t, Finder target) async {
  final elapsed = Stopwatch()..start();
  while (target.evaluate().isEmpty &&
      elapsed.elapsed < const Duration(seconds: 6)) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump(const Duration(milliseconds: 25));
  }
  expect(target, findsOneWidget);
  await t.pumpAndSettle();
}

Future<void> _crop(WidgetTester t, String choice) async {
  await t.tap(find.text(choice).hitTestable());
  await _waitFor(t, find.byType(Slider));
  expect(find.text('Výřez portrétu'), findsOneWidget);
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.text('Uložit').hitTestable());
  await _waitFor(t, _image);
  expect(find.byTooltip('Změnit portrét'), findsOneWidget);
}

void main() {
  late Directory dir;
  late _PortraitVault vault;
  late Transfer input;
  late String document;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-profile-portrait-');
    vault = _PortraitVault(dir)..setPref('locale', 'cs');
    input = Transfer(Atlas('Test'), 'test');
    document = input.attach('Zápis.pdf', utf8.encode('%PDF-1.4'));
    input.atlas.people['a'] = Person('a', 'Anna', 'Bílá')..media.add(document);
  });

  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<String> open(WidgetTester t, Size size) async {
    final id = vault.create(input);
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
    t.widget<TreeView>(find.byType(TreeView)).onPerson('a');
    await t.pumpAndSettle();
    await _tap(t, find.byTooltip('Nastavit portrét'));
    return id;
  }

  testWidgets(
    'Set and reframe a linked photo, then return to initials without losing either file',
    (t) async {
      final photo = input.attach('Anna.png', _png);
      input.atlas.people['a']!.media.add(photo);
      final project = await open(t, const Size(1280, 900));
      expect(find.text('Zápis.pdf').hitTestable(), findsNothing);
      await _crop(t, 'Anna.png');
      final slider = find.byType(Slider);
      await _tap(t, slider);
      final zoom = t.widget<Slider>(slider).value;
      expect(zoom, greaterThan(1));
      await _save(t);
      final saved = vault.open(project);
      expect(saved.media, hasLength(2));
      final person = saved.people['a']!;
      expect(person.media, [document, photo]);
      expect(person.portraitId, photo);
      expect(person.portraitCrop!.zoom, closeTo(zoom, .001));

      await _tap(t, find.byTooltip('Změnit portrét'));
      await _crop(t, 'Upravit výřez');
      expect(t.widget<Slider>(slider).value, closeTo(zoom, .001));
      await t.drag(slider, const Offset(45, 0));
      await t.pumpAndSettle();
      expect(t.widget<Slider>(slider).value, greaterThan(zoom));
      await _save(t);
      expect(
        vault.open(project).people['a']!.portraitCrop!.zoom,
        greaterThan(zoom),
      );

      await _tap(t, find.byTooltip('Změnit portrét'));
      await _tap(t, find.text('Zobrazit iniciály'));
      expect(_image, findsNothing);
      expect(find.byTooltip('Nastavit portrét'), findsOneWidget);
      final restored = vault.open(project);
      expect(restored.people['a']!.portraitId, isNull);
      expect(restored.people['a']!.portraitCrop, isNull);
      expect(restored.people['a']!.media, [document, photo]);
      expect(restored.media, hasLength(2));
      expect(
        vault.bytes(
          restored.media.singleWhere((m) => m['id'] == photo)['hash'],
        ),
        _png,
      );
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'A new portrait is attached only after confirming the crop on a phone',
    (t) async {
      final picker = _PhotoPicker();
      FilePicker.platform = picker;
      final project = await open(t, const Size(390, 810));
      await _crop(t, 'Nahrát fotografii');
      expect(picker.requested, FileType.image);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      final cancelled = vault.open(project);
      expect(cancelled.people['a']!.portraitId, isNull);
      expect(cancelled.people['a']!.media, [document]);
      expect(cancelled.media, hasLength(1));

      await _tap(t, find.byTooltip('Nastavit portrét'));
      await _crop(t, 'Nahrát fotografii');
      await _save(t);
      final saved = vault.open(project);
      final person = saved.people['a']!;
      final photo = saved.media.singleWhere((m) => m['name'] == 'Anna.png');
      expect(person.portraitId, photo['id']);
      expect(person.media, unorderedEquals([document, photo['id']]));
      expect(saved.media, hasLength(2));
      expect(vault.bytes(photo['hash']), _png);
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'Empty image fails cleanly and repairing damaged portrait bytes updates profile and tree',
    (t) async {
      final empty = input.attach('Empty.png', const []);
      final photo = input.attach('Anna.png', _png);
      input.atlas.people['a']!
        ..media.addAll([empty, photo])
        ..portraitId = photo;
      final project = vault.create(input);
      // Corrupt the stored portrait bytes in SQLite before opening the UI.
      vault.open(project);
      vault.active!.execute('UPDATE media SET data=? WHERE hash=?', [
        utf8.encode('corrupt'),
        input.atlas.media.last['hash'],
      ]);
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(1280, 900);
      addTearDown(t.view.reset);
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('tree-portrait-a')), findsNothing);
      final before = vault.reads;
      expect(before, greaterThan(0));
      for (var i = 0; i < 3; i++) {
        await t.pumpWidget(AtlasApp(vault));
        await t.pumpAndSettle();
      }
      expect(vault.reads, before, reason: 'Unchanged damaged portrait');

      t.widget<TreeView>(find.byType(TreeView)).onPerson('a');
      await t.pumpAndSettle();
      expect(_image, findsNothing);

      // Selecting a 0-byte image displays the error dialog without throwing.
      await _tap(t, find.byTooltip('Změnit portrét'));
      await _tap(t, find.text('Empty.png'));
      expect(
        find.textContaining('Fotografii se nepodařilo načíst'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
      await _tap(t, find.text('Zrušit'));

      // Re-uploading the intact photo repairs the hash and refreshes both views.
      FilePicker.platform = _PhotoPicker();
      await _tap(t, find.byTooltip('Změnit portrét'));
      await _crop(t, 'Nahrát fotografii');
      await _save(t);
      await _waitFor(t, find.byKey(const ValueKey('tree-portrait-a')));
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
