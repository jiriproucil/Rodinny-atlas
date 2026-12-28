import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void _resize(WidgetTester t, Size size, FakeViewPadding padding) {
  t.view
    ..physicalSize = size
    ..viewPadding = padding
    ..padding = padding;
}

Future<TreeViewState> _start(
  WidgetTester t,
  Size size, {
  String locale = 'cs',
  FakeViewPadding padding = const FakeViewPadding(),
}) async {
  final dir = Directory.systemTemp.createTempSync('atlas-phone-tree-');
  final vault = Vault(dir)..setPref('locale', locale);
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  final atlas = Atlas('Test')
    ..people['a'] = Person('a', 'Jan', 'Novák', events: [event('DEAT', '1970')])
    ..people['b'] = Person('b', 'Eva', 'Veselá');
  vault.create(Transfer(atlas, 'test'));
  t.view.devicePixelRatio = 1;
  _resize(t, size, padding);
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  return t.state<TreeViewState>(find.byType(TreeView));
}

Future<void> _tap(WidgetTester t, Finder item) async {
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

void main() {
  const landscape = Size(870, 400);
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets(
    'Phone keeps the tree, surname filter and drawer across rotation',
    (t) async {
      final tree = await _start(
        t,
        const Size(400, 870),
        padding: const FakeViewPadding(top: 40, bottom: 20),
      );
      final menu = find.byTooltip('Nabídka');
      final options = find.byTooltip('Možnosti rodokmenu');
      void checkTree(double width, double height) {
        expect(menu.hitTestable(), findsOneWidget);
        expect(options.hitTestable(), findsOneWidget);
        expect(find.text('Prameny'), findsNothing);
        expect(find.text('Celý rodokmen'), findsNothing);
        expect(find.text('Větev osoby'), findsNothing);
        expect(find.text('Podle příjmení'), findsNothing);
        expect(tree.frame.width, width);
        expect(tree.frame.height, greaterThanOrEqualTo(height - 72));
      }

      checkTree(400, 810);
      await _tap(t, options);
      await _tap(t, find.text('Podle příjmení'));
      await _tap(t, find.text('Novák'));
      await _tap(t, find.text('Zobrazit'));
      expect(tree.plan.points.keys, ['a']);
      _resize(
        t,
        landscape,
        const FakeViewPadding(left: 48, top: 24, bottom: 16),
      );
      await t.pumpAndSettle();
      checkTree(822, 360);
      expect(tree.plan.points.keys, ['a']);
      expect(find.textContaining(RegExp('^Novák')), findsOneWidget);
      await _tap(t, find.byTooltip('Zpět'));
      expect(tree.plan.points.length, 2);
      expect(find.text('Rodokmen'), findsOneWidget);
      await _tap(t, menu);
      await _tap(t, find.text('Osoby'));
      expect(find.byType(TreeView), findsNothing);
      expect(menu.hitTestable(), findsOneWidget);
      expect(find.text('Hledat jméno nebo rodné příjmení'), findsOneWidget);
    },
    variant: android,
  );

  testWidgets(
    'Surname search survives showing and dismissing the landscape keyboard',
    (t) async {
      final tree = await _start(t, landscape);
      await _tap(t, find.byTooltip('Možnosti rodokmenu'));
      await _tap(t, find.text('Podle příjmení'));
      await t.enterText(find.byType(TextField), 'novak');
      t.view.viewInsets = const FakeViewPadding(bottom: 220);
      await t.pumpAndSettle();
      expect(find.text('novak'), findsOneWidget);
      await _tap(t, find.text('Novák'));
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('novak'), findsOneWidget);
      await _tap(t, find.text('Zobrazit'));
      expect(tree.plan.points.keys, ['a']);
    },
    variant: android,
  );

  testWidgets(
    'Android Back dismisses the drawer without leaving the selected branch',
    (t) async {
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final tree = await _start(t, landscape);
      final options = find.byTooltip('Možnosti rodokmenu');
      await _tap(t, options);
      await _tap(t, find.text('Větev osoby'));
      await _tap(t, find.text(tree.widget.data.people['b']!.pickerLabel));
      expect(tree.focus, 'b');
      final messenger = t.binding.defaultBinaryMessenger;
      bool? handlesBack;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
          handlesBack = call.arguments as bool;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _tap(t, find.byTooltip('Nabídka'));
      expect(handlesBack, isTrue);
      expect(find.text('Prameny'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(handlesBack, isFalse);
      expect(find.text('Prameny'), findsNothing);
      expect(tree.focus, 'b');
      await _tap(t, options);
      await _tap(t, find.text('Celý rodokmen'));
      expect(tree.focus, isNull);
      expect(tree.plan.points.length, 2);
    },
    variant: android,
  );

  testWidgets(
    'Narrow English tree can toggle dimming without moving the view',
    (t) async {
      final tree = await _start(t, const Size(320, 568), locale: 'en');
      expect(find.byTooltip('Menu').hitTestable(), findsOneWidget);
      await _tap(t, find.byTooltip('Fit to screen'));
      final camera = tree.camera.value.clone();
      final faded = find.ancestor(
        of: find.text('Jan Novák'),
        matching: find.byWidgetPredicate(
          (w) => w is Opacity && w.opacity == .45,
        ),
      );
      for (final expected in [findsOneWidget, findsNothing]) {
        await _tap(t, find.byTooltip('Tree options'));
        await _tap(t, find.text('Dim deceased'));
        expect(find.text('Dim deceased'), findsNothing);
        expect(faded, expected);
        expect(tree.camera.value, camera);
      }
    },
    variant: android,
  );

  testWidgets(
    'Windows retains the sidebar and labelled controls at the same width',
    (t) async {
      await _start(t, landscape);
      expect(find.byTooltip('Nabídka'), findsNothing);
      expect(find.byTooltip('Možnosti rodokmenu'), findsNothing);
      expect(find.text('Osoby').hitTestable(), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Celý rodokmen'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Větev osoby'), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
