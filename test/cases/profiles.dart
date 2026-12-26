import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;

class _Export extends FilePicker {
  _Export(this.target);
  final File target;
  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async => target.path;
}

void main() {
  late Vault vault;
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-qa-card-192-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  Future<String> show(WidgetTester t, Atlas a) async {
    t.view.physicalSize = const Size(1400, 1150);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final id = vault.create(Transfer(a, 'test'));
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
    return id;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.last);
    await t.pumpAndSettle();
    await t.tap(f.last);
    await t.pumpAndSettle();
  }

  Future<String> profile(WidgetTester t, Atlas a) async {
    final id = await show(t, a);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.text('Eva Test'));
    return id;
  }

  testWidgets('editing a death must not invert a cited denial', (t) async {
    final sample = readExchange(
      utf8.encode('''
0 HEAD
1 GEDC
2 VERS 7.0
0 @S@ SOUR
1 TITL Census
0 @P@ INDI
1 NAME Eva /Test/
1 DEAT N
2 SOUR @S@
3 PAGE 1920
0 TRLR
'''),
      'person.ged',
    ).atlas;
    final original = sample.people['P']!.death!;
    expect(original['value'], 'N');
    final id = await profile(t, sample);
    await tap(t, find.byTooltip('Upravit'));
    await t.enterText(
      find.widgetWithText(TextFormField, 'Datum úmrtí (i přibližné)'),
      '1984',
    );
    await tap(t, find.text('Uložit'));
    final deaths = vault.open(id).people['P']!.events;
    expect(deaths, hasLength(2));
    expect(deaths.firstWhere((e) => e['value'] == 'N'), original);
    final confirmed = deaths.singleWhere((e) => e['date'] == '1984');
    expect(confirmed['citations'], isEmpty);
    expect(confirmed['value'], isNot('N'));
    expect(
      deaths.any(
        (e) => e['value'] == 'N' && strings(e['citations']).isNotEmpty,
      ),
      isTrue,
      reason: jsonEncode(deaths),
    );
  });

  testWidgets(
    'citations from different entries on one page must be distinguishable when linking',
    (t) async {
      final a = Atlas('Test')
        ..people['P'] = Person(
          'P',
          'Eva',
          'Test',
          events: [event('BIRT', '1950')],
        );
      a.sources.add({'id': 's', 'title': 'Matrika'});
      for (final text in ['Eva Test', 'Jan Test']) {
        a.citations.add({
          'id': newId(),
          'source': 's',
          'page': '42',
          'text': text,
          'url': '',
          'note': '',
        });
      }
      await profile(t, a);
      await tap(t, find.byTooltip('Připojit citaci'));
      final tiles = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(ListTile),
      );
      expect(tiles, findsNWidgets(2));
      final labels = t
          .widgetList<ListTile>(tiles)
          .map((w) => [w.title, w.subtitle].join(' '))
          .toList();
      expect(labels.toSet(), hasLength(2), reason: labels.toString());
    },
  );

  testWidgets(
    'a deleted profile should close or provide a visible way out after live refresh',
    (t) async {
      final a = Atlas('Test')..people['P'] = Person('P', 'Eva', 'Test');
      final id = await profile(t, a);
      final other = Vault.existing(dir);
      try {
        final external = other.open(id, remember: false)..removePerson('P');
        other.save(external);
      } finally {
        other.close();
      }
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(find.text('Eva Test'), findsNothing);
      final route = ModalRoute.of(t.element(find.byType(Home)))!;
      expect(
        route.isCurrent ||
            find.byTooltip('Zavřít').evaluate().isNotEmpty ||
            find.textContaining('odstraněna').evaluate().isNotEmpty,
        isTrue,
        reason: 'The now blank dialog is still modal and has lost its own close button.',
      );
    },
  );

  test('resupplying the original bytes must repair a damaged copy or fail visibly', () {
    final t = Transfer(Atlas('Test'), 'test')..attach('scan.pdf', [1, 2, 3]);
    final id = vault.create(t);
    final a = vault.open(id);
    vault.active!.execute('UPDATE media SET data=?', [
      Uint8List.fromList([1, 2, 4]),
    ]);
    final fresh = Transfer(Atlas(''), 'draft')
      ..attach('new-scan.pdf', [1, 2, 3]);
    a.journal.add({
      'id': 'log',
      'title': 'Log',
      'note': '',
      'date': '',
      'status': 'pending',
      'person': '',
      'files': fresh.atlas.media,
    });
    try {
      vault.save(a, fresh.blobs);
    } on FormatException {
      return;
    }
    final saved = vault.open(id);
    final file = records(saved.journal.single['files']).single;
    expect(vault.bytes(file['hash']), [
      1,
      2,
      3,
    ], reason: 'The newly supplied file now contains other bytes.');
  });

  final exe = File('release/$appVersion/Windows/agent/bin/atlas.exe');
  test('bundled CLI can read a valid project directory without the separate preferences file', () {
    final id = vault.create(Transfer(demonstration(false), 'test'));
    final copy = Directory(path.join(dir.path, 'recovered'))..createSync();
    File(path.join(dir.path, '$id.atlasdb'))
        .copySync(path.join(copy.path, '$id.atlasdb'));
    final control = Process.runSync(
      exe.absolute.path,
      ['--root', dir.path, 'person', id, 'p4'],
      environment: {'APPDATA': dir.path},
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    expect(control.exitCode, 0, reason: control.stderr.toString());
    final result = Process.runSync(
      exe.absolute.path,
      ['--root', copy.path, 'person', id, 'p4'],
      environment: {'APPDATA': dir.path},
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );
    expect(result.exitCode, 0, reason: result.stderr.toString());
    expect(jsonDecode(result.stdout)['person']['id'], 'p4');
  }, skip: !Platform.isWindows || !exe.existsSync());

  test(
    'Czech search accepts equivalent composed and decomposed surnames',
    () {
      final a = Atlas('Search')
        ..people['A'] = Person('A', 'Eva', 'Nova\u0301kova\u0301');
      expect(
        [a.search('Nováková'), a.search('novakova')],
        [
          ['A'],
          ['A'],
        ],
      );
    },
  );

  test(
    'uppercase project suffix is discoverable on case-insensitive Windows',
    () {
      final id = vault.create(Transfer(Atlas('Recovered'), 'test'));
      final renamed = File(path.join(dir.path, '$id.atlasdb'))
          .renameSync(path.join(dir.path, '$id.ATLASDB'));
      expect(renamed.existsSync(), isTrue);
      expect(vault.open(id).title, 'Recovered');
      expect(vault.projects(), contains(id));
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    'export must not include a person deleted while the format dialog was open',
    (t) async {
      final a = Atlas('Test')
        ..people['P'] = Person('P', 'Eva', 'Deleted')
        ..people['Q'] = Person('Q', 'Jan', 'Kept');
      final id = await show(t, a);
      final output = File(path.join(dir.path, 'export.ged'));
      FilePicker.platform = _Export(output);
      await tap(t, find.text('Projekty'));
      await tap(t, find.text('Exportovat rodokmen'));
      final other = Vault.existing(dir);
      try {
        final changed = other.open(id, remember: false)..removePerson('P');
        other.save(changed);
        expect(other.open(id, remember: false).people.keys, ['Q']);
      } finally {
        other.close();
      }
      await t.pump(const Duration(seconds: 3));
      await tap(t, find.text('GEDCOM 7 (.ged)'));
      // Pump the widget zone between I/O completions, including file close.
      for (var i = 0; i < 60; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 8)),
        );
        await t.pump(const Duration(milliseconds: 10));
        if (find.text('Soubor uložen').evaluate().isNotEmpty ||
            find.textContaining('změnil').evaluate().isNotEmpty) {
          break;
        }
      }
      if (!output.existsSync()) {
        expect(find.textContaining('změnil'), findsWidgets);
        return;
      }
      expect(find.text('Soubor uložen'), findsOneWidget);
      final text = output.readAsStringSync();
      expect(text, contains('Jan /Kept/'));
      expect(text, isNot(contains('Eva /Deleted/')));
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    'landscape search keeps a usable list above the on-screen keyboard',
    (t) async {
      await show(t, demonstration(false));
      t.view.physicalSize = const Size(760, 360);
      addTearDown(t.view.resetViewInsets);
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Najít osobu'));
      expect(t.takeException(), isNull);
      final before = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(ListView),
      );
      expect(t.getSize(before).height, greaterThan(0));
      t.view.viewInsets = const FakeViewPadding(bottom: 180);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final list = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(ListView),
      );
      expect(t.getSize(list).height, greaterThan(0));
    },
  );
}
