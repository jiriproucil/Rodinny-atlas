import 'dart:io';
import 'dart:ui' as ui;

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final compact in [false, true]) {
    testWidgets(
      'Save or cancel parents and siblings with a new person (compact=$compact)',
      (tester) async {
        tester.view.physicalSize = Size(compact ? 360 : 1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final dir = Directory.systemTemp.createTempSync('atlas-entry-');
        final vault = Vault(dir)..setPref('locale', 'cs');
        addTearDown(() {
          vault.close();
          dir.deleteSync(recursive: true);
        });
        final a = Atlas('Test');
        for (final name in ['Rita', 'Tom', 'Eda']) {
          a.people[name] = Person(name, name, '');
        }
        final project = vault.create(Transfer(a, 'test'));
        await tester.pumpWidget(AtlasApp(vault));
        await tester.pumpAndSettle();
        Future<void> tap(Finder f) async {
          await tester.ensureVisible(f.last);
          await tester.pumpAndSettle();
          await tester.tap(f.last);
          await tester.pumpAndSettle();
        }

        Future<void> start(String name) async {
          await tap(
            compact
                ? find.byTooltip('Přidat osobu')
                : find.text('Přidat osobu'),
          );
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Jméno').last,
            name,
          );
          await tap(find.text('Rodiče a sourozenci'));
        }

        Future<void> select(String label, String id) async {
          await tap(find.text(label));
          await tap(find.text(a.people[id]!.pickerLabel));
        }

        Future<void> newParent() async {
          await tap(find.text('Přidat rodiče'));
          await tap(find.text('＋ Zadat nového rodiče'));
          await tester.enterText(
            find.widgetWithText(TextFormField, 'Jméno').last,
            'Iva',
          );
          await tap(find.widgetWithText(CheckboxListTile, 'Zemřel/a'));
          await tap(find.text('Uložit'));
        }

        await start('Jan');
        await newParent();
        await tap(find.text('Zrušit'));
        expect(vault.open(project).people.length, 3);
        await start('Jan');
        await select('Přidat rodiče', 'Rita');
        await newParent();
        await select('Přidat sourozence', 'Tom');
        await select('Přidat sourozence', 'Eda');
        await tap(find.text('Uložit'));
        var saved = vault.open(project);
        final jan = saved.search('Jan').single,
            iva = saved.search('Iva').single;
        expect(saved.people[iva]!.death?['occurred'], isTrue);
        expect(saved.people[iva]!.death?['date'], isEmpty);
        expect(saved.people[jan]!.isDeceased, isFalse);
        expect(saved.familyWithParents({'Rita', iva})!.children.keys.toSet(), {
          jan,
          'Tom',
          'Eda',
        });
        await start('Eva');
        await select('Přidat sourozence', 'Tom');
        await tap(find.textContaining('Převzít rodiče sourozenců'));
        await tap(find.text('Uložit'));
        saved = vault.open(project);
        expect(
          saved.familyWithParents({'Rita', iva})!.children,
          contains(saved.search('Eva').single),
        );
        await start('Ondra');
        await select('Přidat sourozence', 'Tom');
        await tap(find.text('Uložit'));
        saved = vault.open(project);
        final ondra = saved.search('Ondra').single;
        expect(saved.route('Tom', ondra), ['Tom', ondra]);
        expect(saved.siblingsOf(ondra), {'Tom'});
        await start('Dana');
        await select('Přidat rodiče', 'Rita');
        await select('Přidat sourozence', 'Tom');
        await tap(find.text('Uložit'));
        saved = vault.open(project);
        final dana = saved.search('Dana').single;
        expect(saved.familyWithParents({'Rita'})!.children.keys, [dana]);
        expect(saved.siblingsOf(dana), contains('Tom'));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'Route two grandparent branches and a shared parent without crossings',
    (tester) async {
      final a = Atlas('Test');
      final labels = [
        'Rodič A',
        'Rodič B',
        'Dítě A',
        'Dítě B',
        'Prarodič A',
        'Prarodič B',
        'Prarodič C',
        'Prarodič D',
        'Sourozenec',
      ];
      for (final (i, label) in labels.indexed) {
        a.people['$i'] = Person('$i', label, '', sex: i.isEven ? 'M' : 'F');
      }
      a.families.addAll([
        Family('a', ['0', '1'], children: {'3': 'birth', '2': 'birth'}),
        Family('b', ['4'], children: {'1': 'birth'}),
        Family('c', ['5', '4'], children: {'8': 'birth'}),
        Family('d', ['7', '6'], children: {'0': 'birth'}),
      ]);
      final plan = TreePlan(a, null);
      final lines = <(String, Rect)>[];
      for (final route in plan.familyLines) {
        for (final part in route.path.computeMetrics()) {
          final start = part.getTangentForOffset(0)!.position;
          final end = part.getTangentForOffset(part.length)!.position;
          final segment = Rect.fromPoints(start, end).inflate(.1);
          for (final (family, other) in lines) {
            if (family != route.family.id) {
              expect(
                segment.overlaps(other),
                isFalse,
                reason: '$family / ${route.family.id}',
              );
            }
          }
          for (final p in plan.points.values) {
            expect(
              segment.overlaps(
                (p & const Size(cardWidth, cardHeight)).deflate(1),
              ),
              isFalse,
            );
          }
          lines.add((route.family.id, segment));
        }
      }
      expect(plan.familyLines.length, 4);
      final output = Platform.environment['ATLAS_QA_TREE_IMAGE'];
      if (output != null) {
        tester.view.physicalSize = const Size(1100, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final key = GlobalKey();
        await tester.runAsync(() async {
          final face = FontLoader('AtlasSerif')
            ..addFont(rootBundle.load('assets/fonts/PTSerif-Regular.ttf'))
            ..addFont(rootBundle.load('assets/fonts/PTSerif-Bold.ttf'));
          final icons = FontLoader('MaterialIcons')
            ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
          await Future.wait([face.load(), icons.load()]);
        });
        final theme = atlasTheme(false);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme.copyWith(
              textTheme: theme.textTheme.apply(fontFamily: 'AtlasSerif'),
            ),
            home: RepaintBoundary(
              key: key,
              child: Scaffold(
                body: TreeView(
                  data: a,
                  en: false,
                  onPerson: (_) {},
                  onActions: (_) {},
                  onNew: () {},
                  onLinkFamily: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final boundary =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final image = await boundary.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(output).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
      }
    },
  );
}
