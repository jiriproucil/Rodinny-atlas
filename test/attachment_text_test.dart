import 'dart:convert';
import 'dart:typed_data';

import 'package:family_atlas/attachment_text.dart';
import 'package:family_atlas/attachment_viewer.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Plain text preserves line breaks and Czech characters', () {
    const text = 'Říčany\r\n  Jméno: Jiří 🌲';
    expect(decodePlainText(utf8.encode(text)), text);
    expect(decodePlainText(utf8.encode('\uFEFF$text')), text);
    for (final order in [Endian.big, Endian.little]) {
      final data = ByteData(2 + text.length * 2)..setUint16(0, 0xfeff, order);
      for (var i = 0; i < text.length; i++) {
        data.setUint16(2 + 2 * i, text.codeUnitAt(i), order);
      }
      expect(decodePlainText(data.buffer.asUint8List()), text);
    }
    final oldWindows = Uint8List.fromList([
      80,
      248,
      237,
      108,
      105,
      154,
      32,
      158,
      108,
      117,
      157,
      111,
      117,
      232,
      107,
      253,
      32,
      107,
      249,
      242,
    ]);
    expect(decodePlainText(oldWindows), 'Příliš žluťoučký kůň');
  });

  test('An invalid BOM-marked file is not guessed to be legacy text', () {
    for (final bytes in [
      [0xff, 0xfe, 0x41],
      [0xfe, 0xff, 0xd8, 0x00],
      [0xef, 0xbb, 0xbf, 0xff],
      [65, 0, 0, 66],
    ]) {
      expect(
        () => decodePlainText(Uint8List.fromList(bytes)),
        throwsFormatException,
      );
    }
  });

  testWidgets('TXT scrolls, zooms and keeps external opening available', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final files = <Json>[
      {'name': 'long.TxT'},
      {'name': 'empty.txt'},
      {'name': 'invalid.txt'},
      {'name': 'missing.txt'},
    ];
    final source = 'První řádek\n${'Další řádek\n' * 100}Poslední řádek';
    Json? opened;
    await t.pumpWidget(
      MaterialApp(
        home: AttachmentViewer(
          files: files,
          initialIndex: 0,
          t: (_, en) => en,
          readBytes: (file) => switch (files.indexOf(file)) {
            0 => utf8.encode(source),
            1 => Uint8List(0),
            2 => Uint8List.fromList([0xff, 0xfe, 0x41]),
            _ => throw const FormatException('Missing bytes'),
          },
          openDocument: (file) async {
            opened = file;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String tooltip) async {
      await t.tap(find.byTooltip(tooltip));
      await t.pumpAndSettle();
    }

    final content = find.text(source);
    expect(
      find.ancestor(of: content, matching: find.byType(SelectionArea)),
      findsOneWidget,
    );
    double size() => t.widget<Text>(content).style!.fontSize!;
    final normal = size();
    await tap('Zoom in');
    expect(size(), normal * 1.25);
    final top = t.getTopLeft(content).dy;
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, -180));
    await t.pumpAndSettle();
    expect(t.getTopLeft(content).dy, lessThan(top));
    expect(opened, isNull);
    await tap('Open in app');
    expect(opened, same(files.first));
    await tap('Next attachment');
    expect(content, findsNothing);
    expect(find.text('Empty document'), findsOneWidget);
    expect(find.byTooltip('Zoom in'), findsNothing);
    await tap('Next attachment');
    expect(find.text('Unable to decode this text.'), findsOneWidget);
    await t.tap(find.text('Open in app'));
    expect(opened, same(files[2]));
    await tap('Next attachment');
    expect(find.text('Unable to read file'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
