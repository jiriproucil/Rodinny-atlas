import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:family_atlas/tree_pdf.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _PdfPicker extends FilePicker {
  String? destination;
  String? suggestedName;
  List<String>? extensions;

  @override
  Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Uint8List? bytes,
    bool lockParentWindow = false,
  }) async {
    suggestedName = fileName;
    extensions = allowedExtensions;
    return destination;
  }
}

// The font bundle and desktop file writer use real I/O during widget tests.
Future<void> _pumpUntil(WidgetTester tester, bool Function() finished) async {
  final clock = Stopwatch()..start();
  while (!finished() && clock.elapsed < const Duration(seconds: 10)) {
    await tester.pump(const Duration(milliseconds: 16));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  expect(finished(), isTrue);
}

void main() {
  late Directory dir;
  late Vault vault;
  late Atlas atlas;
  late _PdfPicker picker;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-tree-pdf-ui-');
    vault = Vault(dir);
    atlas = Atlas('Rodina');
    for (var i = 0; i < 8; i++) {
      atlas.people['p$i'] = Person('p$i', 'Čeněk $i', 'Šimůnek');
    }
    vault.create(Transfer(atlas, 'test'));
    picker = _PdfPicker();
    FilePicker.platform = picker;
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  testWidgets(
    'Export from a focused branch saves the full-size tree and keeps the view',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      vault.setPref('locale', 'cs');
      final output = File('${dir.path}/strom.pdf');
      picker.destination = output.path;
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      tree.select('p0');
      await tester.pumpAndSettle();
      expect(tree.plan.points.keys, ['p0']);
      final camera = tree.camera.value.clone();
      await tester.tap(find.byTooltip('Možnosti rodokmenu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uložit celý rodokmen jako PDF'));
      await _pumpUntil(
        tester,
        () => find.text('PDF uloženo').evaluate().isNotEmpty,
      );

      expect(picker.suggestedName, 'Rodina.pdf');
      expect(picker.extensions, ['pdf']);
      final saved = latin1.decode(output.readAsBytesSync());
      expect(saved, startsWith('%PDF-'));
      final whole = await tester.runAsync(() => buildWholeTreePdf(atlas));
      final mediaBox = RegExp(r'/MediaBox\s*\[[^\]]+\]');
      final fullPage = mediaBox.firstMatch(latin1.decode(whole!))!.group(0);
      expect(mediaBox.firstMatch(saved)!.group(0), fullPage);
      expect(tree.focus, 'p0');
      expect(tree.plan.points.keys, ['p0']);
      expect(tree.camera.value, camera);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Projects export offers PDF in English and respects save dialog cancellation',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      vault.setPref('locale', 'en');
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Projects'));
      await tester.pumpAndSettle();
      final export = find.text('Export family tree');
      await tester.ensureVisible(export);
      await tester.tap(export);
      await tester.pumpAndSettle();
      await tester.tap(find.text('PDF · whole tree'));
      await _pumpUntil(tester, () => picker.suggestedName != null);
      await tester.pumpAndSettle();
      expect(picker.suggestedName, 'Rodina.pdf');
      expect(find.text('PDF saved'), findsNothing);
      expect(dir.listSync().where((f) => f.path.endsWith('.pdf')), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
