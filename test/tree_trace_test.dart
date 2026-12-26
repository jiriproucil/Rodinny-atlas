import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Lines extends TestRecordingCanvas {
  final strokes = <(Path, Paint)>[];

  @override
  Rect getLocalClipBounds() => Rect.largest;

  @override
  void drawCircle(Offset c, double radius, Paint paint) {}

  @override
  void drawPath(Path path, Paint paint) =>
      strokes.add((path, Paint.from(paint)));
}

void main() {
  for (final overview in [false, true]) {
    testWidgets('Hover traces family without navigating (overview=$overview)', (
      tester,
    ) async {
      final data = Atlas('Test');
      for (final id in ['A', 'B', 'C', 'D']) {
        data.people[id] = Person(id, id, '');
      }
      if (overview) {
        for (var i = 0; i < 125; i++) {
          data.people['x$i'] = Person('x$i', 'X', '');
        }
      }
      data.families.addAll([
        Family('ab', ['A'], children: {'B': 'birth'}),
        Family('bc', ['B'], children: {'C': 'birth'}),
        Family('cd', ['C'], children: {'D': 'birth'}),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TreeView(
              data: data,
              en: false,
              onPerson: (_) {},
              onActions: (_) {},
              onNew: () {},
              onLinkFamily: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      tree.fit();
      if (overview) {
        tree.move(.2, tree.plan.points['B']! + const Offset(100, 36));
      }
      await tester.pumpAndSettle();
      final plan = tree.plan;
      final camera = tree.camera.value.clone();
      final ids = {
        for (final link in plan.familyLines) link.path: link.family.id,
      };
      Map<String, Paint> lines() {
        final art = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .firstWhere(
              (w) =>
                  w.painter != null &&
                  tester.getSize(find.byWidget(w)) == plan.size,
            );
        final canvas = _Lines();
        art.painter!.paint(canvas, plan.size);
        // Each family gets a wider underlay to separate unrelated crossings.
        expect(canvas.strokes, hasLength(ids.length * 2));
        for (var i = 0; i < canvas.strokes.length; i += 2) {
          final (path, outline) = canvas.strokes[i];
          final (over, ink) = canvas.strokes[i + 1];
          expect(path, same(over));
          expect(outline.strokeWidth, greaterThan(ink.strokeWidth + 3));
        }
        return {for (final (path, paint) in canvas.strokes) ids[path]!: paint};
      }

      final base = lines();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(
        tester.getCenter(
          overview ? find.byType(InteractiveViewer) : find.text('B').last,
        ),
      );
      await tester.pumpAndSettle();
      final traced = lines();
      expect(traced.keys.first, 'cd');
      expect(traced['cd']!.color.a, lessThan(0.6));
      for (final id in ['ab', 'bc']) {
        expect(traced[id]!.color.a, 1);
        expect(traced[id]!.strokeWidth, greaterThan(base[id]!.strokeWidth));
      }
      expect(tree.plan, same(plan));
      expect(tree.camera.value, camera);
      expect(tree.focus, isNull);
      expect(tree.history, isEmpty);
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      expect(lines().values.map((p) => p.color.a), everyElement(1));
    });
  }
}
