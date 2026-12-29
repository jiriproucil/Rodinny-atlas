import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _open(WidgetTester t, String page) async {
  final dir = Directory.systemTemp.createTempSync('atlas-library-1152-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    t.platformDispatcher.clearTextScaleFactorTestValue();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  if (page == 'Projekty') {
    for (var i = 0; i < 10; i++) {
      vault.create(Transfer(Atlas('Project $i'), 'test'));
    }
  }
  final atlas = Atlas('Test')..journal.add({'id': 'j', 'title': 'Nález'});
  vault.create(Transfer(atlas, 'test'));
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1250, 900);
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  await _tap(t, find.text(page));
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.hitTestable().first);
  await t.pumpAndSettle();
}

Future<void> _smallScreen(WidgetTester t) async {
  t.view.physicalSize = const Size(320, 720);
  t.platformDispatcher.textScaleFactorTestValue = 2;
  await t.pumpAndSettle();
}

void main() {
  testWidgets('The tree logo sits above the menu and adapts to the theme', (
    t,
  ) async {
    await _open(t, 'Nastavení');
    final logos = find.byWidgetPredicate(
      (widget) =>
          widget is Image &&
          widget.image is ResizeImage &&
          (widget.image as ResizeImage).imageProvider ==
              const AssetImage('assets/atlas-tree.png'),
    );
    expect(
      t.getBottomLeft(logos.first).dy,
      lessThan(t.getTopLeft(find.text('Rodokmen')).dy),
    );
    expect(t.widget<Image>(logos.first).color, const Color(0xffe7d7ac));
    await t.ensureVisible(find.text(appVersion));
    await t.pumpAndSettle();
    expect(t.widget<Image>(logos.last).color, const Color(0xff234332));
    Scrollable.of(t.element(find.text(appVersion))).position.jumpTo(0);
    await t.pumpAndSettle();
    await _smallScreen(t);
    await _tap(t, find.text('Podle systému'));
    await _tap(t, find.text('Tmavý'));
    await t.scrollUntilVisible(
      find.text(appVersion),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(t.widget<Image>(logos).color, const Color(0xffe7d7ac));
    expect(t.getSize(find.text(appVersion)).height, lessThan(60));
    await _tap(t, find.byTooltip('Nabídka'));
    final logo = find.descendant(of: find.byType(Drawer), matching: logos);
    expect(
      t.getBottomLeft(logo).dy,
      lessThan(t.getTopLeft(find.text('Rodokmen')).dy),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Theme selection fits a narrow screen with larger text', (
    t,
  ) async {
    await _open(t, 'Nastavení');
    await _smallScreen(t);
    expect(t.takeException(), isNull);
    await _tap(t, find.text('Podle systému'));
    await _tap(t, find.text('Tmavý'));
    expect(find.text('Tmavý').hitTestable(), findsOneWidget);
  });

  testWidgets('Research actions remain accessible at double text size', (
    t,
  ) async {
    await _open(t, 'Badatelský deník');
    await _smallScreen(t);
    await _tap(t, find.text('Nález'));
    expect(t.takeException(), isNull);
    expect(find.byTooltip('Odstranit záznam').hitTestable(), findsOneWidget);
    await _tap(t, find.text('Upravit zápis'));
    expect(find.text('Zápis do deníku'), findsOneWidget);
  });

  testWidgets(
    'Opening settings from a scrolled projects page starts at the top',
    (t) async {
      await _open(t, 'Projekty');
      t.view.physicalSize = const Size(1250, 695);
      await t.pumpAndSettle();
      await t.dragFrom(const Offset(700, 600), const Offset(0, -350));
      await t.pumpAndSettle();
      expect(find.text('Místní projekty').hitTestable(), findsNothing);
      await t.dragFrom(const Offset(114, 530), const Offset(0, -245));
      await t.pumpAndSettle();
      await _tap(t, find.text('Nastavení'));
      expect(find.text('Prostředí').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'A landscape research entry keeps edits when the keyboard closes',
    (t) async {
      await _open(t, 'Badatelský deník');
      t.view.physicalSize = const Size(870, 400);
      await t.pumpAndSettle();
      await _tap(t, find.text('Nový zápis'));
      await t.enterText(
        find.widgetWithText(TextFormField, 'Název nebo otázka'),
        'Matrika',
      );
      t.view.viewInsets = const FakeViewPadding(bottom: 230);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _tap(t, find.text('Uložit'));
      expect(find.text('Matrika'), findsOneWidget);
    },
  );
}
