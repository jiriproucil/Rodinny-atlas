import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/agent_prompt.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Json proposal(Atlas atlas, String project) => {
  'projectId': project,
  'revision': atlas.revision,
  'personId': 'p4',
  'event': {
    'id': atlas.people['p4']!.birth!['id'],
    'type': 'BIRT',
    'place': 'Tábor',
    'date': '12 MAR 1877',
  },
  'citation': {
    'source': {'id': 's1'},
    'page': '19',
    'text': 'Testovací přepis',
  },
};

void main() {
  test('AI instructions retain the selected card and use its revision', () {
    final atlas = demonstration(true)..revision = 29;
    atlas.people['p4']!.note = 'First line\nSecond line';
    final card = agentCard(atlas, 'example', 'p4');
    final prompt = agentPrompt(card, (cs, en) => en);
    expect(prompt, startsWith('Prepare one proposed change'));
    expect(prompt, contains('finding'));
    expect(prompt, contains(agentEventTypes.join(', ')));
    final copied = jsonDecode(prompt.split('\n').last);
    expect(copied, card);
    expect(copied['proposalTemplate']['revision'], 29);
  });

  test('Only a single bare or fenced proposal is accepted on paste', () {
    final change = proposal(demonstration(false), 'example');
    final raw = jsonEncode(change);
    final fenced = '```json\n$raw\n```';
    for (final text in [raw, fenced, ' ```\r\n$raw\r\n``` ']) {
      expect(parseClipboardProposal(text), change);
    }
    for (final text in [
      'Intro\n$fenced',
      '$fenced\nExplanation',
      '$fenced\n$fenced',
      '```json\n{"unknown":true}\n```',
      '```dart\n$raw\n```',
    ]) {
      expect(() => parseClipboardProposal(text), throwsFormatException);
    }
    expect(() => parseProposal(fenced), throwsFormatException);
  });

  test('Card resolves family roles and only the relevant evidence', () {
    final atlas = demonstration(false);
    final card = agentCard(atlas, 'project', 'p4');
    expect(card['relatives']['parent'].map((p) => p['id']), contains('p0'));
    expect(
      card['families'].any((f) => f['children']['p9'] == 'adopted'),
      isTrue,
    );
    expect(card['sources'].single['id'], 's1');
    expect(card['citations'].single['id'], 'c1');
    expect(card.containsKey('journal'), isFalse);
    expect(card['proposalTemplate']['revision'], atlas.revision);
  });

  test('Existing evidence survives enrichment and conflicting facts remain reviewable', () {
    final a = demonstration(false);
    final old = a.people['p4']!.birth!;
    final change = proposal(a, 'A');
    final n = a.people['p4']!.events.length;
    for (final invalid in [
      {...change, 'personId': 'p5'},
      {...change, 'revision': 1},
      {...change, 'projectId': 'B'},
      {
        ...change,
        'event': {'type': 'BIRT', 'place': 'Tábor'},
      },
      {
        ...change,
        'event': {...change['event'], 'date': '1910'},
      },
      {
        ...change,
        'citation': {'id': 'missing'},
      },
    ]) {
      expect(
        () => prepareProposal(a, 'A', invalid, expectedPerson: 'p4'),
        throwsFormatException,
      );
      expect(old['date'], '1877');
      expect(a.citations, hasLength(1));
    }
    final preview = prepareProposal(a, 'A', change);
    expect(preview['before']['date'], '1877');
    expect(old['citations'], containsAll(['c1', preview['citation']['id']]));
    expect(old['date'], '12 MAR 1877');
    expect(a.people['p4']!.events, hasLength(n));
    final finding = prepareProposal(a, 'A', {
      'projectId': 'A',
      'revision': 0,
      'personId': 'p4',
      'finding': {
        'title': 'Rozpor v matrice',
        'note': 'Podle druhé knihy se rok liší.',
      },
    });
    expect(finding['finding']['status'], 'pending');
    expect(old['date'], '12 MAR 1877');
    expect(a.journal.last['person'], isEmpty);
    expect(a.journal.last['subject'], a.people['p4']!.pickerLabel);
    a.validate();
  });

  testWidgets(
    'Clipboard preview, cancellation, save, and live refresh with an editor open',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final dir = Directory.systemTemp.createTempSync('atlas-agent-ui-');
      final vault = Vault(dir);
      final project = vault.create(Transfer(demonstration(false), 'test'));
      final external = Vault.existing(dir);
      addTearDown(() {
        external.close();
        vault.close();
        dir.deleteSync(recursive: true);
      });
      String clipboard = '';
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = call.arguments['text'];
        }
        if (call.method == 'Clipboard.getData') return {'text': clipboard};
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Osoby').first);
      await tester.enterText(find.byType(TextField), 'Frantisek');
      await tester.pumpAndSettle();
      await tap(find.text('František Novotný'));
      await tap(find.text('Kopírovat kartu'));
      final card = jsonDecode(clipboard);
      expect(card['projectId'], project);
      expect(card['person']['id'], 'p4');
      await tap(find.text('Kopírovat pro AI'));
      expect(find.textContaining('Atlas nic neodesílá.'), findsOneWidget);
      await tap(find.text('Zrušit'));
      expect(jsonDecode(clipboard), card);
      await tap(find.text('Kopírovat pro AI'));
      await tap(find.text('Zkopírovat'));
      expect(clipboard, startsWith('Připrav jeden návrh změny'));
      expect(jsonDecode(clipboard.split('\n').last), card);
      final atlas = external.open(project, remember: false);
      clipboard = jsonEncode(proposal(atlas, project));
      await tap(find.text('Vložit návrh změn'));
      expect(find.textContaining('1877 → 12 MAR 1877'), findsOneWidget);
      await tap(find.text('Zrušit'));
      expect(external.reloadIfChanged(atlas.revision), isNull);
      clipboard = '```json\n$clipboard\n```';
      await tap(find.text('Vložit návrh změn'));
      await tap(find.text('Uložit změnu'));
      final reloaded = external.reloadIfChanged(atlas.revision);
      expect(reloaded, isNotNull);
      final updated = reloaded!;
      expect(updated.people['p4']!.birth!['place'], 'Tábor');
      expect(find.text('Narození · 12 MAR 1877'), findsOneWidget);
      // A prepared edit in an open dialog must never overwrite a later CLI write.
      final suggestion = {
        'projectId': project,
        'personId': 'p4',
        'revision': updated.revision,
        'event': {'type': 'RESI', 'date': '1901', 'place': 'Písek'},
        'citation': {'id': 'c1'},
      };
      clipboard = jsonEncode(suggestion);
      await tap(find.text('Vložit návrh změn'));
      prepareProposal(updated, project, {
        ...suggestion,
        'event': {'type': 'RESI', 'date': '1900', 'place': 'Praha'},
      });
      external.save(updated);
      await tester.pump(const Duration(seconds: 3));
      await tap(find.text('Uložit změnu'));
      expect(find.textContaining('Projekt se mezitím změnil'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tap(find.text('Kopírovat kartu'));
      final refreshed = jsonDecode(clipboard);
      expect(refreshed['revision'], updated.revision);
      expect(refreshed['person']['events'].last['place'], 'Praha');
      expect(external.reloadIfChanged(updated.revision), isNull);
      expect(tester.takeException(), isNull);
    },
  );
}
