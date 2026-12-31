import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _RecordPicker extends FilePicker {
  _RecordPicker([this.fileName = 'Doklad.pdf']);
  final String fileName;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = true,
    int compressionQuality = 30,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async {
    expect(allowedExtensions, contains('pdf'));
    final bytes = utf8.encode('%PDF-1.6 test record');
    return FilePickerResult([
      PlatformFile(name: fileName, size: bytes.length, bytes: bytes),
    ]);
  }
}

const _record = {
  'people': [
    {
      'id': 'a',
      'given': 'Anna',
      'surname': 'Novotná',
      'sex': 'F',
      'role': 'dítě',
      'page': '12',
      'evidence': 'Anna, dcera Jana Novotného',
      'events': [
        {
          'type': 'BIRT',
          'date': '1905',
          'place': 'Nová Ves',
          'page': '12',
          'evidence': 'narozena v Nové Vsi',
        },
        {
          'type': 'BAPM',
          'date': '11. 5. 1905',
          'uncertain': true,
          'evidence': 'pokřtěna 11. května',
        },
      ],
    },
    {
      'id': 'b',
      'given': 'Jan',
      'surname': 'Novotný',
      'sex': 'M',
      'role': 'otec',
      'page': '12',
      'evidence': 'otec Jan Novotný, rolník',
      'events': [
        {
          'type': 'OCCU',
          'value': 'rolník',
          'page': '12',
          'evidence': 'rolník v Nové Vsi',
        },
      ],
    },
    {
      'id': 'c',
      'given': 'Marie',
      'surname': 'Králová',
      'role': 'kmotra',
      'page': '12',
      'uncertain': true,
      'evidence': 'Marie Králová, snad z Prahy',
    },
  ],
  'links': [
    {
      'from': 'b',
      'to': 'a',
      'kind': 'parent',
      'page': '12',
      'evidence': 'dcera Jana Novotného',
    },
  ],
};

void main() {
  for (final mode in ['save', 'stale', 'cancel', 'pdf']) {
    testWidgets('Record review · $mode', (t) async {
      final dir = Directory.systemTemp.createTempSync('atlas-review-');
      final vault = Vault(dir)
        ..setPref('locale', 'cs')
        ..setPref('theme', 'dark');
      FlutterSecureStorage.setMockInitialValues({'atlas.gemini': 'dummy'});
      addTearDown(() {
        FlutterSecureStorage.setMockInitialValues({});
        t.view.reset();
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final a = Atlas('Ukázková rodina');
      a.people['existing'] = Person(
        'existing',
        'Anna',
        'Novotná',
        events: [event('BIRT', '1905')],
        note: 'LOCAL_ONLY',
      );
      final transfer = Transfer(a, 'test');
      final pdf = mode == 'pdf' || mode == 'stale';
      if (pdf) {
        FilePicker.platform = mode == 'pdf'
            ? _RecordPicker('Doklad.jpg')
            : _RecordPicker();
      }
      final fileId = pdf
          ? null
          : transfer.attach(
              'Matrika narozených 1905.png',
              File('assets/novotni-1908.png').readAsBytesSync(),
            );
      final id = vault.create(transfer);
      final before = vault.open(id).revision;
      var requests = 0;
      await http.runWithClient(
        () async {
          t.view
            ..devicePixelRatio = 1
            ..physicalSize = const Size(1440, 1120);
          await t.pumpWidget(AtlasApp(vault));
          await t.pumpAndSettle();
          Future<void> tap(Finder f) async {
            await t.ensureVisible(f.first);
            await t.pumpAndSettle();
            await t.tap(f.first);
            await t.pumpAndSettle();
          }

          Future<void> press(String s) => tap(find.text(s));
          await press('Prameny');
          await press('Přečíst doklad pomocí AI');
          if (pdf) {
            await press('Vybrat fotografii nebo PDF');
            expect(vault.open(id).media, isEmpty);
          } else {
            await press('Vybrat z Pramenů');
            await press('Matrika narozených 1905.png');
          }
          expect(find.text('Odeslat doklad ke čtení?'), findsOneWidget);
          expect(requests, 0);
          if (mode == 'cancel') {
            await press('Zrušit');
            expect(requests, 0);
            expect(vault.open(id).revision, before);
            return;
          }
          await t.tap(find.text('Odeslat doklad'));
          await t.pump();
          await t.runAsync(() => Future<void>.delayed(Duration.zero));
          await t.pumpAndSettle();
          expect(requests, 1);
          expect(find.text('Kontrola dokladu'), findsOneWidget);
          expect(
            t
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Náhled změn'),
                )
                .onPressed,
            isNull,
          );
          await tap(find.textContaining('Anna Novotná · 1905'));
          final father = find.byKey(const ValueKey('record-person-b'));
          await tap(
            find.descendant(of: father, matching: find.text('Nová osoba')),
          );
          await tap(find.textContaining('Rodič · Jan Novotný'));
          if (mode == 'pdf') {
            await tap(find.byTooltip('Upravit událost'));
            await t.enterText(
              find.widgetWithText(TextFormField, 'Místo'),
              'Dolní Ves',
            );
            await t.enterText(
              find.widgetWithText(TextFormField, 'Úryvek z dokladu'),
              'narozena v Dolní Vsi',
            );
            await press('Použít');
          }
          expect(vault.open(id).revision, before);
          await press('Náhled změn');
          expect(
            find.textContaining('Nová osoba · Jan Novotný'),
            findsOneWidget,
          );
          await press('Zpět ke kontrole');
          expect(vault.open(id).revision, before);
          if (mode == 'save') {
            t.view.physicalSize = const Size(375, 780);
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            t.view.physicalSize = const Size(1440, 1120);
            await t.pumpAndSettle();
          }
          await press('Náhled změn');
          if (mode == 'stale') {
            final changed = vault.open(id)..title = 'Mezitím upraveno';
            vault.save(changed);
          }
          await press('Uložit změny');
          final saved = vault.open(id);
          expect(saved.revision, before + 1);
          if (mode == 'stale') {
            expect(find.text('Změny se neuložily'), findsOneWidget);
            expect(saved.people, hasLength(1));
            expect(saved.sources, isEmpty);
            expect(saved.media, isEmpty);
            expect(saved.title, 'Mezitím upraveno');
            return;
          }
          expect(find.text('Kontrola dokladu'), findsNothing);
          expect(saved.people, hasLength(2));
          final child = saved.people['existing']!;
          expect(child.events, hasLength(1));
          expect(child.birthPlace, pdf ? 'Dolní Ves' : 'Nová Ves');
          expect(child.media, [fileId ?? saved.media.single['id']]);
          if (pdf) {
            expect(saved.media.single['name'], 'Doklad.pdf');
            expect(saved.citations.first['text'], 'narozena v Dolní Vsi');
            expect(
              utf8.decode(vault.bytes(saved.media.single['hash'])),
              '%PDF-1.6 test record',
            );
          }
          expect(saved.media, hasLength(1));
          expect(saved.sources, hasLength(1));
          expect(saved.citations, hasLength(2));
          expect(
            saved.families.single.parents.single,
            saved.search('Jan').single,
          );
          expect(saved.families.single.children.containsKey(child.id), isTrue);
          expect(requests, 1);
        },
        () => MockClient((request) async {
          requests++;
          expect(request.url.host, 'generativelanguage.googleapis.com');
          expect(request.body, isNot(contains('LOCAL_ONLY')));
          expect(request.body, isNot(contains('Matrika narozených')));
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'candidates': [
                  {
                    'finishReason': 'STOP',
                    'content': {
                      'parts': [
                        {'text': jsonEncode(_record)},
                      ],
                    },
                  },
                ],
              }),
            ),
            200,
          );
        }),
      );
    });
  }

  testWidgets(
    'Disambiguates namesakes in relationship editing and adds detected extension to extensionless file',
    (t) async {
      final dir = Directory.systemTemp.createTempSync('atlas-review-namesake-');
      final vault = Vault(dir)..setPref('locale', 'cs');
      FlutterSecureStorage.setMockInitialValues({'atlas.gemini': 'dummy'});
      addTearDown(() {
        FlutterSecureStorage.setMockInitialValues({});
        t.view.reset();
        vault.close();
        dir.deleteSync(recursive: true);
      });
      vault.create(Transfer(Atlas('Jmenovci'), 'test'));
      FilePicker.platform = _RecordPicker('Matrika 1905.05.12');
      const namesakeRecord = {
        'people': [
          {
            'id': 'p1',
            'given': 'Jan',
            'surname': 'Novák',
            'sex': 'M',
            'role': 'dítě',
            'page': '1',
            'evidence': 'Jan, syn Jana Nováka',
          },
          {
            'id': 'p2',
            'given': 'Jan',
            'surname': 'Novák',
            'sex': 'M',
            'role': 'otec',
            'page': '1',
            'evidence': 'otec Jan Novák',
          },
        ],
        'links': [
          {
            'from': 'p1',
            'to': 'p2',
            'kind': 'parent',
            'page': '1',
            'evidence': 'syn Jana Nováka',
          },
        ],
      };
      await http.runWithClient(
        () async {
          t.view
            ..devicePixelRatio = 1
            ..physicalSize = const Size(1440, 1120);
          await t.pumpWidget(AtlasApp(vault));
          await t.pumpAndSettle();
          Future<void> tap(Finder f) async {
            await t.ensureVisible(f.first);
            await t.pumpAndSettle();
            await t.tap(f.first);
            await t.pumpAndSettle();
          }

          await tap(find.text('Prameny'));
          await tap(find.text('Přečíst doklad pomocí AI'));
          await tap(find.text('Vybrat fotografii nebo PDF'));
          await t.tap(find.text('Odeslat doklad'));
          await t.pump();
          await t.runAsync(() => Future<void>.delayed(Duration.zero));
          await t.pumpAndSettle();

          for (final id in ['p1', 'p2']) {
            await tap(
              find.descendant(
                of: find.byKey(ValueKey('record-person-$id')),
                matching: find.text('Nová osoba'),
              ),
            );
          }
          expect(
            find.textContaining('Rodič · Jan Novák · dítě · #1'),
            findsOneWidget,
          );
          await tap(find.byTooltip('Upravit vazbu'));
          await tap(find.text('Rodič · Jan Novák · dítě · #1').last);
          await tap(find.text('Rodič · Jan Novák · otec · #2').last);
          await tap(find.text('Použít'));
          await tap(find.textContaining('Rodič · Jan Novák · otec · #2'));
          await tap(find.text('Náhled změn'));
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.textContaining(
                'Rodič · Jan Novák · otec · #2   /   Dítě · Jan Novák · dítě · #1',
              ),
            ),
            findsOneWidget,
          );
          await tap(find.text('Uložit změny'));

          final saved = vault.open(vault.current!);
          expect(saved.media.single['name'], 'Matrika 1905.05.12.pdf');
          expect(saved.people.values.map((p) => p.name), [
            'Jan Novák',
            'Jan Novák',
          ]);
          expect(saved.families.single.parents, hasLength(1));
          expect(saved.families.single.children, hasLength(1));
          expect(t.takeException(), isNull);
        },
        () => MockClient(
          (_) async => http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'candidates': [
                  {
                    'finishReason': 'STOP',
                    'content': {
                      'parts': [
                        {'text': jsonEncode(namesakeRecord)},
                      ],
                    },
                  },
                ],
              }),
            ),
            200,
          ),
        ),
      );
    },
  );
}
