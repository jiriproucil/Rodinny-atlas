import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:family_atlas/tree_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Atlas atlas) => MaterialApp(
  home: Scaffold(
    resizeToAvoidBottomInset: false,
    body: TreeView(
      data: atlas,
      en: true,
      onPerson: (_) {},
      onActions: (_) {},
      onNew: () {},
      onLinkFamily: () {},
    ),
  ),
);

Atlas _people(int count) {
  final data = Atlas('Test');
  for (var i = 0; i < count; i++) {
    data.people['p$i'] = Person('p$i', 'Adam $i', 'Novák');
  }
  return data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('A name outside the embedded font does not break the PDF', () async {
    final data = Atlas('Test');
    data.people['a'] = Person('a', 'Jan', '王');
    final bytes = await buildWholeTreePdf(data);
    final pdf = latin1.decode(bytes);
    final content = RegExp(r'/Contents\s+(\d+) 0 R').firstMatch(pdf)![1]!;
    final header = RegExp(
      '^$content 0 obj\\s*<<([^>]*)>>\\s*stream\\r?\\n',
      multiLine: true,
    ).firstMatch(pdf)!;
    final dict = header[1]!;
    final length = int.parse(RegExp(r'/Length\s+(\d+)').firstMatch(dict)![1]!);
    final body = bytes.sublist(header.end, header.end + length);
    final stream = latin1.decode(
      dict.contains('/FlateDecode') ? zlib.decode(body) : body,
    );
    expect(stream, contains('/ActualText <FEFF004a0061006e0020738b>'));
    expect(stream, contains('EMC'));
    expect(data.people['a']!.name, 'Jan 王');
    data.people['b'] = Person('b', 'C\u030Cene\u030Ck', 'Říha');
    data.people['c'] = Person('c', 'Štěpán', '🪶');
    expect(await buildWholeTreePdf(data), isNotEmpty);
  });

  test(
    'Dated and undated households keep all parent links above their children',
    () {
      final random = math.Random(1131);
      for (var trial = 0; trial < 60; trial++) {
        final data = _people(32);
        for (var i = 0; i < 32; i++) {
          if (random.nextBool()) {
            data.people['p$i']!.events.add(event('BIRT', '${1830 + i * 6}'));
          }
          if (i == 0) continue;
          final parents = {'p${random.nextInt(i)}', 'p${random.nextInt(i)}'};
          data.families.add(
            Family(
              'f$i',
              parents.toList(),
              children: {
                'p$i': 'birth',
                if (i + 1 < 32 && random.nextBool()) 'p${i + 1}': 'adopted',
              },
            ),
          );
        }
        data.validate();
        for (final visible in [
          null,
          data.people.keys.where((id) => random.nextBool()).toSet(),
        ]) {
          final plan = TreePlan(data, visible);
          final points = plan.points;
          expect(points.keys, unorderedEquals(visible ?? data.people.keys));
          for (final f in data.families) {
            for (final p in f.parents.where(points.containsKey)) {
              for (final c in f.children.keys.where(points.containsKey)) {
                expect(points[p]!.dy + cardHeight, lessThan(points[c]!.dy));
              }
            }
          }
        }
      }
    },
  );

  test('Time fields and negative birth records do not skew chronology', () {
    final data = _people(3);
    data.people['p0']!.events.add(event('BIRT', '1870'));
    data.people['p1']!.events.add(event('BIRT', '1910-01-01T00:00:00.000Z'));
    data.people['p2']!.events.addAll([
      event('BIRT', '1790')..['value'] = ' n ',
      event('BIRT', '1910'),
    ]);
    final points = TreePlan(data, null).points;
    expect(points['p1']!.dy, points['p2']!.dy);
    expect(points['p1']!.dy, greaterThan(points['p0']!.dy));
  });

  testWidgets('A small window with large text leaves usable tree controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 280);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_app(_people(2)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final tree = tester.state<TreeViewState>(find.byType(TreeView));
    expect(tree.frame.height, greaterThan(110));
    await tester.ensureVisible(find.text('Link a family'));
    await tester.pumpAndSettle();
    expect(find.text('Link a family').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'Back keeps the viewed person on screen after rotating the phone',
    (tester) async {
      tester.view.physicalSize = const Size(1250, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final atlas = _people(8);
      await tester.pumpWidget(_app(atlas));
      await tester.pumpAndSettle();
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      tree.select('p0');
      await tester.pumpAndSettle();
      tree.select('p1');
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(360, 720);
      await tester.pumpAndSettle();
      tree.back();
      await tester.pumpAndSettle();
      expect(find.text('Adam 0 Novák').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('Removing people from an open overview leaves visible cards', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_people(60)));
    await tester.pumpAndSettle();
    final tree = tester.state<TreeViewState>(find.byType(TreeView));
    tree.move(1, tree.plan.points['p59']! + const Offset(100, 36));
    await tester.pumpAndSettle();
    expect(find.text('Adam 59 Novák').hitTestable(), findsOneWidget);
    await tester.pumpWidget(_app(_people(1)));
    await tester.pumpAndSettle();
    expect(find.text('Adam 0 Novák').hitTestable(), findsOneWidget);
  });

  testWidgets('Large names in the branch heading leave room for the tree', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 410);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final data = _people(1);
    data.people['p0']!.given = 'Long name ' * 60;
    await tester.pumpWidget(_app(data));
    await tester.pumpAndSettle();
    final tree = tester.state<TreeViewState>(find.byType(TreeView));
    tree.select('p0');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tree.frame.height, greaterThan(100));
  });

  testWidgets('Surname search remains usable with the landscape keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_people(2)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('By surname'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'novak');
    tester.view.viewInsets = const FakeViewPadding(bottom: 165);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final search = tester.widget<EditableText>(find.byType(EditableText));
    expect(search.controller.text, 'novak');
    expect(search.focusNode.hasFocus, isTrue);
    await tester.tap(find.text('Novák'));
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Novák · 2 / 2'), findsOneWidget);
  });
}
