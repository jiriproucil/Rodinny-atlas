import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Broken catalogue records are rejected before reaching the viewer', () {
    final project = Atlas('Test').toJson();
    for (final fields in <Json>[
      {
        'media': [
          {'hash': 'a', 'name': 'scan.png'},
        ],
      },
      {
        'media': [
          {'id': 'm', 'hash': 'a', 'name': 34},
        ],
      },
      {
        'media': [
          {'id': 'm', 'name': 'scan.png'},
        ],
      },
      {
        'sources': [
          {
            'id': 's',
            'title': ['x'],
          },
        ],
      },
      {
        'sources': [
          {
            'id': 's',
            'title': 'x',
            'media': [17],
          },
        ],
      },
      {
        'sources': [
          {'id': 's'},
        ],
        'citations': [
          {'id': 'c', 'source': 's', 'text': false},
        ],
      },
      {
        'journal': [
          {'id': 'j', 'subject': <String>[], 'person': 'p'},
        ],
      },
      {
        'journal': [
          {'id': 'j', 'status': false},
        ],
      },
      {
        'journal': [
          {
            'id': 'j',
            'files': ['bad file'],
          },
        ],
      },
      {
        'journal': [
          {
            'id': 'j',
            'files': [
              {'id': 'new', 'hash': 'test'},
            ],
          },
        ],
      },
    ]) {
      expect(
        () => Atlas.read({...project, ...fields}),
        throwsFormatException,
        reason: fields.toString(),
      );
    }
  });

  test('Older catalogue metadata is readable without modifying the input', () {
    final project = <String, dynamic>{
      ...Atlas('Test').toJson(),
      'sources': [
        {'id': 's', 'ref': 14},
      ],
      'citations': [
        {'id': 'c', 'source': 's', 'page': 12},
      ],
      'journal': [
        {'id': 'j', 'date': 1900},
      ],
      'media': [
        {'id': 'm', 'hash': 'a'},
      ],
    };
    final original = jsonEncode(project);
    final atlas = Atlas.read(project);
    expect(jsonEncode(project), original);
    expect(atlas.sources.single['title'], 's');
    expect(atlas.sources.single['ref'], '14');
    expect(atlas.citations.single['page'], '12');
    expect(atlas.journal.single['date'], '1900');
    expect(atlas.media.single['name'], 'attachment');
  });
  testWidgets(
    'Searching a filtered file list on a compact phone with keyboard',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('atlas-phone-');
      final vault = Vault(dir)..setPref('locale', 'en');
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
        tester.view.reset();
      });
      final sample = Transfer(Atlas('Fixture'), 'test');
      sample.attach('scan.txt', [1, 2]);
      vault.create(sample);
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      for (final finder in [
        find.byTooltip('Menu'),
        find.text('Sources'),
        find.text('Files'),
      ]) {
        await tester.tap(finder.hitTestable().first);
        await tester.pumpAndSettle();
      }
      final input = find.byType(TextField).hitTestable().first;
      await tester.enterText(input, 'scan');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('scan.txt').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('An untitled legacy entry can be opened and deleted', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('atlas-untitled-');
    final vault = Vault(dir)..setPref('locale', 'cs');
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
      tester.view.reset();
    });
    final sample = Transfer(Atlas('Fixture'), 'test');
    sample.atlas.journal.add({'id': 'j', 'note': 'Starší poznámka'});
    final project = vault.create(sample);
    tester.view.physicalSize = const Size(1100, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    for (final finder in [
      find.text('Badatelský deník'),
      find.text('Zápis bez názvu'),
      find.byTooltip('Odstranit záznam'),
      find.text('Odstranit'),
    ]) {
      await tester.tap(finder.hitTestable().first);
      await tester.pumpAndSettle();
    }
    expect(vault.open(project).journal, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
