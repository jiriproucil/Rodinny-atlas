import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _panel = find.byKey(const ValueKey<String>('person-profile'));

Future<TreeViewState> _start(
  WidgetTester t,
  Size size, {
  List<Json>? events,
}) async {
  final dir = Directory.systemTemp.createTempSync('atlas-person-panel-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  final atlas = demonstration(false);
  if (events != null) {
    atlas.people['p10']!.events
      ..clear()
      ..addAll(events);
  }
  vault.create(Transfer(atlas, 'test'));
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  final tree = t.state<TreeViewState>(find.byType(TreeView));
  tree.select('p10');
  await t.pumpAndSettle();
  return tree;
}

Future<void> _checkSlide(
  WidgetTester t,
  Rect area, {
  required bool opening,
}) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 80));
  final partial = t.getRect(_panel);
  expect(partial.left, greaterThan(area.left));
  expect(partial.left, lessThan(area.right));
  expect(partial.top, closeTo(area.top, 1));
  await t.pumpAndSettle();
  if (opening) {
    expect(t.getRect(_panel), area);
  } else {
    expect(_panel, findsNothing);
  }
}

void main() {
  testWidgets(
    'Profile orders dates and places undated facts before death without changing stored events',
    (t) async {
      final events = [
        {...event('BURI', 'MAY 1950'), 'id': 'burial'},
        {...event('DEAT', '31. 5. 1950'), 'id': 'death'},
        {...event('OCCU', ''), 'id': 'work'},
        {...event('RESI', '1930-12-01'), 'id': 'winter'},
        {...event('EDUC', 'ABT 1930'), 'id': 'approx'},
        {...event('EVEN', ''), 'id': 'spring', 'datePhrase': '2. 4. 1930'},
        {...event('EVEN', '3. února 1930'), 'id': 'february'},
        {...event('EVEN', 'September 1, 1930'), 'id': 'september'},
        {...event('BIRT', ''), 'id': 'birth'},
        {...event('RESI', ''), 'id': 'home'},
      ];
      final tree = await _start(t, const Size(1440, 900), events: events);
      tree.widget.onPerson('p10');
      await t.pumpAndSettle();
      const expected = [
        'birth',
        'february',
        'approx',
        'spring',
        'september',
        'winter',
        'work',
        'home',
        'death',
        'burial',
      ];
      var y = double.negativeInfinity;
      for (final id in expected) {
        final top = t.getTopLeft(find.byKey(ValueKey('profile-event-$id'))).dy;
        expect(top, greaterThan(y), reason: id);
        y = top;
      }
      expect(tree.widget.data.people['p10']!.events, events);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Undated death precedes a dated burial, a negated death does not end the timeline',
    (t) async {
      final tree = await _start(
        t,
        const Size(1440, 900),
        events: [
          {...event('BURI', '1940'), 'id': 'burial'},
          {...event('DEAT', ''), 'id': 'death'},
          {...event('DEAT', '1920'), 'value': 'N', 'id': 'negated'},
          {...event('RESI', ''), 'id': 'home'},
        ],
      );
      tree.widget.onPerson('p10');
      await t.pumpAndSettle();
      double y(String id) =>
          t.getTopLeft(find.byKey(ValueKey('profile-event-$id'))).dy;
      expect(y('negated'), lessThan(y('home')));
      expect(y('home'), lessThan(y('death')));
      expect(y('death'), lessThan(y('burial')));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Profile slides over the chart and Back preserves the paternal tree and its history',
    (t) async {
      const size = Size(1440, 900);
      final chart = Rect.fromLTRB(212, 0, size.width, size.height);
      final tree = await _start(t, size);
      await t.tap(find.text('Otcovská linie'));
      await t.pumpAndSettle();
      tree.zoom(1.15);
      await t.pumpAndSettle();
      final camera = tree.camera.value.clone();
      final historyLength = tree.history.length;
      const paternal = {'p10', 'p7', 'p4', 'p0'};
      expect(tree.plan.points.keys.toSet(), paternal);

      await t.tap(find.byTooltip('Karta osoby').hitTestable().first);
      await _checkSlide(t, chart, opening: true);
      final back = find.descendant(
        of: _panel,
        matching: find.byTooltip('Zpět'),
      );
      await t.tap(back);
      await _checkSlide(t, chart, opening: false);

      expect(t.state<TreeViewState>(find.byType(TreeView)), same(tree));
      expect(tree.camera.value, camera);
      expect(tree.history.length, historyLength);
      expect(tree.focus, 'p10');
      expect(tree.plan.points.keys.toSet(), paternal);
      await t.tap(find.byTooltip('Zpět'));
      await t.pumpAndSettle();
      expect(tree.expanded, {'p10'});
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'Android system Back closes a full-width profile and keeps the fan in place',
    (t) async {
      const size = Size(390, 810);
      final tree = await _start(t, size);
      await t.tap(find.byTooltip('Možnosti rodokmenu'));
      await t.pumpAndSettle();
      await t.tap(find.text('Vějíř'));
      await t.pumpAndSettle();
      tree.zoom(1.15);
      await t.pumpAndSettle();
      final camera = tree.camera.value.clone();
      final historyLength = tree.history.length;
      expect(find.byTooltip('Generace předků'), findsOneWidget);
      await t.tap(
        find.descendant(
          of: find.byType(InteractiveViewer),
          matching: find.text('Alena Novotná'),
        ),
      );
      await _checkSlide(t, Offset.zero & size, opening: true);
      await t.binding.handlePopRoute();
      await _checkSlide(t, Offset.zero & size, opening: false);

      expect(t.state<TreeViewState>(find.byType(TreeView)), same(tree));
      expect(tree.camera.value, camera);
      expect(tree.history.length, historyLength);
      expect(tree.focus, 'p10');
      expect(find.byTooltip('Generace předků'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
