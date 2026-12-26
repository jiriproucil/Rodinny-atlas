import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final count in [1000, 10000]) {
    testWidgets('First frame, search and branch navigation for $count persons', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final dir = Directory.systemTemp.createTempSync('atlas-frames-'),
          v = Vault(dir);
      addTearDown(() {
        v.close();
        dir.deleteSync(recursive: true);
      });
      final a = Atlas('Bench $count');
      for (var i = 0; i < count; i++) {
        a.people['p$i'] = Person('p$i', 'Osoba $i', 'Novák');
        if (i > 0) {
          a.families.add(
            Family('f$i', ['p${(i - 1) ~/ 3}'], children: {'p$i': 'birth'}),
          );
        }
      }
      v.create(Transfer(a, 'test'));
      final w = Stopwatch()..start();
      await tester.pumpWidget(AtlasApp(v));
      await tester.pumpAndSettle();
      final opened = w.elapsedMilliseconds;
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      expect(tree.plan.points.length, count);
      final before = tree.camera.value.getMaxScaleOnAxis();
      tree.zoom(1.25);
      expect(tree.camera.value.getMaxScaleOnAxis(), greaterThan(before));
      w.reset();
      final id = tree.widget.data.search('Osoba 887 ').first;
      final search = w.elapsedMicroseconds;
      w.reset();
      tree.select(id);
      await tester.pumpAndSettle();
      final branch = w.elapsedMilliseconds;
      w.reset();
      tree.whole();
      await tester.pumpAndSettle();
      final overview = w.elapsedMilliseconds;
      expect(tree.plan.points.length, count);
      expect(tester.takeException(), isNull);
      // ignore: avoid_print
      print(
        'FRAMES $count: open ${opened}ms, search ${search}us, branch ${branch}ms, overview ${overview}ms',
      );
    });
  }
}
