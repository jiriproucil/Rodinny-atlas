import 'dart:io';

import 'package:family_atlas/feature_guide.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart' show newId;
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('About opens the Czech guide even without an open project', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('atlas-guide-');
    // An empty directory would load the demo and open a project.
    File('${dir.path}/${newId()}.atlasdb').writeAsBytesSync([0, 1, 2]);
    final vault = Vault(dir)..setPref('locale', 'cs');
    addTearDown(() {
      t.view.reset();
      vault.close();
      dir.deleteSync(recursive: true);
    });
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1210, 900);
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
    expect(vault.current, isNull);
    await _tap(t, find.text('Nastavení').first);
    final open = find.text('Popis funkcí');
    await t.ensureVisible(open);
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(open).dy,
      greaterThan(t.getTopLeft(find.text('O aplikaci')).dy),
    );
    expect(find.text('Licence'), findsOneWidget);
    await _tap(t, open);
    expect(find.text('První tři osoby'), findsOneWidget);
    for (final (chapter, example) in [
      ('Rodokmen', 'Podle příjmení'),
      ('Osoby a rodina', 'Přidání příbuzného z karty'),
      ('Prameny', 'Citace konkrétního zápisu'),
      ('Badatelský deník', 'Nová otázka k pátrání'),
      ('Všechny soubory', 'Umístění a typ souboru'),
      ('Projekty', 'Úplná záloha'),
      ('Nastavení', 'Přeložit vybraný zápis'),
    ]) {
      await _tap(t, find.text(chapter).first);
      expect(find.text(example), findsOneWidget);
    }
    await _tap(t, find.byType(BackButton));
    expect(find.byType(FeatureGuide), findsNothing);
    expect(open.hitTestable(), findsOneWidget);
    expect(vault.current, isNull);
  });

  testWidgets('Search matches across chapters, ignores accents and clears', (
    t,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1140, 760);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(home: FeatureGuide(en: false), theme: atlasTheme(false)),
    );
    await t.pumpAndSettle();
    await _tap(t, find.text('Prameny'));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyF);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    final search = find.byType(TextField);
    expect(t.widget<TextField>(search).focusNode!.hasFocus, isTrue);
    await t.enterText(search, '  PRIJMENI   novak  ');
    await t.pumpAndSettle();
    expect(find.text('Podle příjmení'), findsOneWidget);
    expect(find.text('Hledání v seznamu osob'), findsOneWidget);
    await t.enterText(search, 'otcovska linie');
    await t.pumpAndSettle();
    expect(find.text('Otcovská a mateřská linie'), findsOneWidget);
    await t.enterText(search, 'vejir generace');
    await t.pumpAndSettle();
    expect(find.text('Počet generací ve vějíři'), findsOneWidget);
    await t.enterText(search, 'pridat sourozence');
    await t.pumpAndSettle();
    expect(
      find.textContaining('Přidat partnera, Přidat sourozence a Přidat dítě'),
      findsOneWidget,
    );
    await t.enterText(search, 'vybrat pramen nahled zmen');
    await t.pumpAndSettle();
    expect(find.text('Kontrola dokladu a uložení změn'), findsOneWidget);
    await t.enterText(search, 'gedzip vyrez');
    await t.pumpAndSettle();
    expect(find.textContaining('1 GiB'), findsOneWidget);
    await t.enterText(search, 'xyzwqxyzwq');
    await t.pumpAndSettle();
    expect(find.textContaining('Žádné téma'), findsOneWidget);
    await _tap(t, find.byTooltip('Vymazat hledání'));
    expect(find.text('Založení pramene'), findsOneWidget);
    expect(t.widget<TextField>(search).controller!.text, isEmpty);
  });

  testWidgets('English chapters expand and survive search on a narrow phone', (
    t,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(320, 720);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(() {
      t.view.reset();
      t.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await t.pumpWidget(
      MaterialApp(home: FeatureGuide(en: true), theme: atlasTheme(true)),
    );
    await t.pumpAndSettle();
    expect(find.text('Feature guide'), findsOneWidget);
    expect(find.text('Popis funkcí'), findsNothing);
    await _tap(t, find.text('Family tree'));
    expect(find.text('By surname'), findsOneWidget);
    final search = find.byType(TextField);
    await t.enterText(search, 'maternal line');
    await t.pumpAndSettle();
    expect(find.text('Paternal and maternal lines'), findsOneWidget);
    await t.enterText(search, 'fan chart');
    await t.pumpAndSettle();
    expect(find.text('Tree and ancestor fan chart'), findsOneWidget);
    await t.enterText(search, 'add sibling');
    await t.pumpAndSettle();
    expect(
      find.textContaining('Add partner, Add sibling and Add child'),
      findsOneWidget,
    );
    await t.enterText(search, 'choose source preview changes');
    await t.pumpAndSettle();
    expect(find.text('Review document and save changes'), findsOneWidget);
    await t.enterText(search, 'gedzip crops');
    await t.pumpAndSettle();
    expect(find.textContaining('1 GiB'), findsOneWidget);
    await t.enterText(search, 'GEDZIP');
    await t.pumpAndSettle();
    expect(find.text('Import GEDCOM or GEDZIP'), findsOneWidget);
    t.view.physicalSize = const Size(720, 320);
    t.view.viewInsets = const FakeViewPadding(bottom: 186);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(search).focusNode!.hasFocus, isTrue);
    expect(t.widget<TextField>(search).controller!.text, 'GEDZIP');
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    t.view.physicalSize = const Size(320, 720);
    await t.pumpAndSettle();
    await _tap(t, find.byTooltip('Clear search'));
    expect(find.text('By surname'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
