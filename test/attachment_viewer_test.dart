import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/attachment_viewer.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart' show Pdfrx, PdfViewer, PdfVisibleRenderState;

Future<void> _pumpUntil(WidgetTester tester, bool Function() done) async {
  final timer = Stopwatch()..start();
  while (!done() && timer.elapsed < const Duration(seconds: 12)) {
    await tester.pump(const Duration(milliseconds: 25));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  expect(done(), isTrue);
}

void main() {
  testWidgets(
    'Tree profile opens the selected attachment and browses only its files',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync(
        'atlas-attachment-viewer-',
      );
      final vault = Vault(dir);
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final project = Transfer(
        Atlas('Test')..people['a'] = Person('a', 'Anna', 'Bílá'),
        'test',
      );
      final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
      );
      final image = project.attach('matrika.png', png);
      const transcript = 'Křest v Říčanech\nSvědci z Prahy';
      final document = project.attach('přepis.txt', utf8.encode(transcript));
      project.attach('jiná osoba.png', [4, 5]);
      project.atlas.people['a']!.media.addAll([image, document]);
      vault.create(project);
      vault.setPref('locale', 'cs');
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      tester.widget<TreeView>(find.byType(TreeView)).onPerson('a');
      await tester.pumpAndSettle();
      final selected = find.text('přepis.txt');
      await tester.scrollUntilVisible(
        selected,
        350,
        scrollable: find
            .descendant(
              of: find.byKey(const ValueKey<String>('person-profile')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(selected);
      await tester.pumpAndSettle();
      Finder insideViewer(Finder finder) =>
          find.descendant(of: find.byType(AttachmentViewer), matching: finder);
      expect(find.text('2 / 2'), findsOneWidget);
      expect(find.text(transcript), findsOneWidget);
      expect(find.byTooltip('Otevřít v aplikaci'), findsOneWidget);
      await tester.tap(insideViewer(find.byTooltip('Přiblížit')));
      await tester.pumpAndSettle();
      expect(find.text('125 %'), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(
              find
                  .widgetWithIcon(IconButton, Icons.chevron_right)
                  .hitTestable(),
            )
            .onPressed,
        isNull,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text('1 / 2'), findsOneWidget);
      final preview = insideViewer(find.byType(InteractiveViewer));
      final transform = tester
          .widget<InteractiveViewer>(preview)
          .transformationController!;
      await tester.tap(insideViewer(find.byTooltip('Přiblížit')));
      await tester.pumpAndSettle();
      expect(transform.value.getMaxScaleOnAxis(), 1.5);
      expect(find.text('150 %'), findsOneWidget);
      await tester.tap(insideViewer(find.byTooltip('Oddálit')));
      await tester.pumpAndSettle();
      expect(transform.value, Matrix4.identity());
      await tester.tap(insideViewer(find.byTooltip('Přiblížit')));
      await tester.tap(find.byTooltip('Další příloha'));
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      expect(insideViewer(find.text(transcript)), findsOneWidget);
      expect(insideViewer(find.text('100 %')), findsOneWidget);
      await tester.tap(find.byTooltip('Předchozí příloha'));
      await tester.pumpAndSettle();
      expect(find.text('100 %'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('2 / 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Zavřít').hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentViewer), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Deleting a zoomed PDF replaces it in place with the next PDF, even if unreadable',
    (tester) async {
      final doc = pw.Document();
      for (final page in ['One', 'Two']) {
        doc.addPage(pw.Page(build: (_) => pw.Center(child: pw.Text(page))));
      }
      final bytes = (await tester.runAsync(doc.save))!;
      final files = [
        {'name': 'matrika.PDF', 'hash': 'two-pages'},
        {'name': 'broken.PDF', 'hash': 'damaged'},
      ];
      Pdfrx.cacheDirectoryPath = Directory.systemTemp.path;
      Json? opened, deleted;
      await tester.pumpWidget(
        MaterialApp(
          home: AttachmentViewer(
            files: files,
            initialIndex: 0,
            readBytes: (file) =>
                file == files.first ? bytes : Uint8List.fromList([1, 2, 3]),
            openDocument: (file) async {
              opened = file;
            },
            onDelete: (file) async {
              deleted = file;
              return true;
            },
            t: (cs, _) => cs,
          ),
        ),
      );
      final pdf = tester.widget<PdfViewer>(find.byType(PdfViewer)).controller!;
      await _pumpUntil(
        tester,
        () => pdf.visibleRenderState.value == PdfVisibleRenderState.ready,
      );
      expect(pdf.pageCount, 2);
      expect(find.text('Strana 1 / 2'), findsOneWidget);
      final initial = pdf.currentZoom;
      await tester.tap(find.byTooltip('Přiblížit'));
      await _pumpUntil(tester, () => pdf.currentZoom > initial + 0.01);
      await tester.pump(const Duration(milliseconds: 300));
      await pdf.goToPage(pageNumber: 2, duration: Duration.zero);
      await _pumpUntil(
        tester,
        () =>
            pdf.pageNumber == 2 &&
            pdf.visibleRenderState.value == PdfVisibleRenderState.ready,
      );
      final trash = find.byTooltip('Smazat přílohu');
      final close = find.byTooltip('Zavřít');
      final gap = tester.getCenter(close) - tester.getCenter(trash);
      expect(gap.dx, inInclusiveRange(40, 56));
      expect(gap.dy, 0);
      await tester.tap(trash);
      await _pumpUntil(
        tester,
        () => find.text('PDF nelze zobrazit').evaluate().isNotEmpty,
      );
      expect(deleted, same(files.first));
      expect(files, hasLength(2));
      expect(find.text('broken.PDF'), findsOneWidget);
      expect(find.byTooltip('Další příloha'), findsNothing);
      await tester.tap(find.text('Otevřít v aplikaci'));
      expect(opened, files.last);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
