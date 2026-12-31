import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/attachment_viewer.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  for (final platform in [TargetPlatform.windows, TargetPlatform.android]) {
    testWidgets(
      'A life event opens only files from its citations and their sources',
      (tester) async {
        final dir = Directory.systemTemp.createTempSync('atlas-event-files-');
        final vault = Vault(dir)..setPref('locale', 'cs');
        addTearDown(() {
          tester.view.reset();
          vault.close();
          dir.deleteSync(recursive: true);
        });
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = platform == TargetPlatform.android
              ? const Size(360, 800)
              : const Size(1280, 900);

        final atlas = Atlas('Test');
        final project = Transfer(atlas, 'test');
        final image = base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
        );
        final photo = project.attach('Snímek.png', image);
        // The same bytes may belong to two distinct media records.
        final copy = project.attach('Kopie.png', image);
        final pdf = pw.Document()
          ..addPage(pw.Page(build: (_) => pw.SizedBox()));
        final scan = project.attach(
          'Matrika.pdf',
          (await tester.runAsync(pdf.save))!,
        );
        const text = 'Anna se narodila v Českém Brodě.';
        final transcript = project.attach('Přepis.txt', utf8.encode(text));
        final register = project.attach(
          'Obsah.txt',
          utf8.encode('Obsah knihy'),
        );
        final death = project.attach('Úmrtí.txt', utf8.encode('Úmrtní zápis'));
        final personal = project.attach('Osobní.txt', [1]);
        final unrelated = project.attach('Jiná osoba.txt', [2]);

        // Store sources and citations in a different order than the event.
        atlas.sources.addAll([
          {'id': 'list', 'title': 'Seznam'},
          {
            'id': 'album',
            'title': 'Album',
            'media': [copy],
          },
          {
            'id': 'book',
            'title': 'Matrika',
            'media': [scan, register],
          },
        ]);
        atlas.citations.addAll([
          {'id': 'job', 'source': 'list', 'page': '8'},
          {
            'id': 'album-entry',
            'source': 'album',
            'media': [transcript, photo],
          },
          {
            'id': 'other-page',
            'source': 'book',
            'media': [death],
          },
          {
            'id': 'page',
            'page': '42',
            'source': 'book',
            'media': [scan, transcript],
          },
        ]);
        atlas.people['a'] = Person(
          'a',
          'Anna',
          'Bílá',
          media: [personal],
          events: [
            {
              ...event('BIRT', '1870'),
              'id': 'born',
              'citations': ['page', 'album-entry'],
            },
            {...event('RESI', '1900'), 'id': 'address'},
            {
              ...event('OCCU', '1905'),
              'id': 'work',
              'citations': ['job'],
            },
            {
              ...event('DEAT', '1930'),
              'id': 'died',
              'citations': ['other-page'],
            },
          ],
        );
        atlas.people['b'] = Person('b', 'Eva', 'Nová', media: [unrelated]);
        vault.create(project);
        await tester.pumpWidget(AtlasApp(vault));
        await tester.pumpAndSettle();
        tester.widget<TreeView>(find.byType(TreeView)).onPerson('a');
        await tester.pumpAndSettle();

        Finder row(String eventId, String id) =>
            find.byKey(ValueKey('event-file-$eventId-$id'));
        Finder toggle(String eventId) =>
            find.byKey(ValueKey('event-files-toggle-$eventId'));
        Finder citations(String eventId) =>
            find.byKey(ValueKey('event-citations-toggle-$eventId'));
        Finder citation(String eventId, String id) =>
            find.byKey(ValueKey('event-citation-$eventId-$id'));
        void expectCount(Finder button, IconData icon, int count) {
          expect(button, findsOneWidget);
          expect(
            find.descendant(of: button, matching: find.byIcon(icon)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: button, matching: find.text('$count')),
            findsOneWidget,
          );
        }

        Future<void> tapToggle(Finder button) async {
          await tester.ensureVisible(button);
          await tester.pumpAndSettle();
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        final expected = [scan, transcript, photo, register, copy];
        final deathFiles = [death, scan, register];
        void expectFiles(String eventId, List<String> visible) {
          for (final file in atlas.media) {
            final id = file['id'] as String;
            expect(
              row(eventId, id),
              visible.contains(id) ? findsOneWidget : findsNothing,
            );
          }
        }

        expectCount(toggle('born'), Icons.attach_file, expected.length);
        expectCount(toggle('died'), Icons.attach_file, deathFiles.length);
        expect(
          find.byKey(const ValueKey('profile-event-address')),
          findsOneWidget,
        );
        expect(toggle('address'), findsNothing);
        expect(citations('address'), findsNothing);
        expect(toggle('work'), findsNothing);
        expectCount(citations('work'), Icons.menu_book_outlined, 1);
        expectCount(citations('born'), Icons.menu_book_outlined, 2);
        expectCount(citations('died'), Icons.menu_book_outlined, 1);
        expect(citation('born', 'page'), findsNothing);
        expect(find.text('Matrika · 42'), findsNothing);
        expect(find.text('Seznam · 8'), findsNothing);
        expectFiles('address', const []);
        expectFiles('born', const []);
        expectFiles('died', const []);

        await tapToggle(toggle('born'));
        expectFiles('born', expected);
        expectFiles('died', const []);
        await tapToggle(citations('born'));
        expect(citation('born', 'page'), findsOneWidget);
        expect(citation('born', 'album-entry'), findsOneWidget);
        expect(find.text('Matrika · 42'), findsOneWidget);
        expect(citation('died', 'other-page'), findsNothing);
        expectFiles('born', expected);
        await tapToggle(citations('work'));
        expect(citation('work', 'job'), findsOneWidget);
        expect(find.text('Seznam · 8'), findsOneWidget);
        await tapToggle(citations('born'));
        expect(find.text('Matrika · 42'), findsNothing);
        expect(citation('born', 'album-entry'), findsNothing);
        expect(citation('work', 'job'), findsOneWidget);
        expectFiles('born', expected);
        await tapToggle(citations('work'));
        expect(citation('work', 'job'), findsNothing);
        await tapToggle(toggle('died'));
        expectFiles('born', expected);
        expectFiles('died', deathFiles);

        Future<void> checkGallery(String file, String preview) async {
          final target = row('born', file);
          await tester.ensureVisible(target);
          await tester.pumpAndSettle();
          await tester.tap(target);
          await tester.pumpAndSettle();
          final viewer = find.byType(AttachmentViewer);
          final gallery = tester.widget<AttachmentViewer>(viewer);
          expect(gallery.files.map((m) => m['id']), orderedEquals(expected));
          expect(gallery.initialIndex, expected.indexOf(file));
          expect(gallery.onDelete, isNull);
          expect(
            find.descendant(of: viewer, matching: find.text(preview)),
            findsOneWidget,
          );
          await tester.tap(
            find.descendant(of: viewer, matching: find.byTooltip('Zavřít')),
          );
          await tester.pumpAndSettle();
          expect(viewer, findsNothing);
          expect(target.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        await checkGallery(transcript, text);
        await checkGallery(register, 'Obsah knihy');

        await tapToggle(toggle('born'));
        expectFiles('born', const []);
        expectFiles('died', deathFiles);
        expectCount(toggle('born'), Icons.attach_file, expected.length);
        await tapToggle(toggle('died'));
        expectFiles('died', const []);
        expectCount(toggle('died'), Icons.attach_file, deathFiles.length);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
