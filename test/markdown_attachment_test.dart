import 'dart:convert';

import 'package:family_atlas/attachment_viewer.dart';
import 'package:family_atlas/model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Markdown renders offline, preserves Czech and supports zoom, links, and navigation',
    (tester) async {
      final files = <Json>[
        {'name': 'zápis.MD'},
        {'name': 'poškozený.markdown'},
        {'name': 'prázdný.md'},
      ];
      final bytes = [
        Uint8List.fromList([
          0xef,
          0xbb,
          0xbf,
          ...utf8.encode('''
# Původ rodiny

- **Místo**: Říčany

| Rok | Matrika |
|---|---|
| 1843 | Farnost |

[Citace](katalog/42)

![Popis mapy](https://example.invalid/mapa.png)
'''),
        ]),
        Uint8List.fromList([0xff, 0xfe, 0xff]),
        Uint8List(0),
      ];
      Json? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: AttachmentViewer(
            files: files,
            initialIndex: 0,
            readBytes: (file) => bytes[files.indexOf(file)],
            openDocument: (file) async {
              saved = file;
            },
            t: (cs, _) => cs,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Markdown>(find.byType(Markdown)).data,
        startsWith('# Původ rodiny'),
      );
      expect(find.text('Původ rodiny', findRichText: true), findsOneWidget);
      expect(find.textContaining('Říčany', findRichText: true), findsOneWidget);
      expect(find.byType(Table), findsOneWidget);
      expect(find.text('Popis mapy'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      final originalSize = tester
          .widget<Markdown>(find.byType(Markdown))
          .styleSheet!
          .p!
          .fontSize!;
      await tester.tap(find.byTooltip('Přiblížit'));
      await tester.pumpAndSettle();
      expect(find.text('125 %'), findsOneWidget);
      expect(
        tester.widget<Markdown>(find.byType(Markdown)).styleSheet!.p!.fontSize,
        originalSize * 1.25,
      );
      await tester.tap(find.text('Citace', findRichText: true));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(SelectableText, 'katalog/42'), findsOneWidget);
      await tester.tap(find.text('Zavřít'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Uložit kopii'));
      await tester.pumpAndSettle();
      expect(saved, files.first);
      await tester.tap(find.byTooltip('Další příloha'));
      await tester.pumpAndSettle();
      expect(find.textContaining('UTF-8'), findsOneWidget);
      expect(find.text('Původ rodiny', findRichText: true), findsNothing);
      await tester.tap(find.text('Uložit jako…'));
      await tester.pumpAndSettle();
      expect(saved, files[1]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('Prázdný dokument'), findsOneWidget);
      expect(find.byTooltip('Přiblížit'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
