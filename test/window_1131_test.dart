import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<Vault> start(WidgetTester t, Transfer project) async {
    final root = Directory.systemTemp.createTempSync('atlas-window-');
    final vault = Vault(root);
    vault.create(project);
    t.view.physicalSize = const Size(1240, 880);
    t.view.devicePixelRatio = 1;
    addTearDown(() {
      t.view.reset();
      vault.close();
      root.deleteSync(recursive: true);
    });
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
    return vault;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f.hitTestable().first);
    await t.pumpAndSettle();
  }

  testWidgets('A short desktop window keeps project navigation usable', (
    t,
  ) async {
    await start(t, Transfer(Atlas('Fixture'), 'test'));
    await tap(t, find.text('Projekty'));
    t.view.physicalSize = const Size(930, 180);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.drag(find.byType(ListView).first, const Offset(0, -450));
    await t.pumpAndSettle();
    await tap(t, find.text('Nastavení'));
    expect(find.text('Prostředí'), findsOneWidget);
    expect(t.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'Source files show the abbreviation and preserve staged people on resize',
    (t) async {
      final input = Transfer(
        Atlas('Test')..people['a'] = Person('a', 'Anna', 'Veselá'),
        'test',
      );
      final mid = input.attach('scan.jpg', [1, 2, 3]);
      input.atlas.sources.add({
        'id': 's',
        'title': '',
        'abbr': 'Kronika',
        'media': [mid],
      });
      final vault = await start(t, input);
      await tap(t, find.text('Prameny'));
      await tap(t, find.text('Soubory'));
      expect(find.text('Kronika').hitTestable(), findsOneWidget);
      await tap(t, find.text('Katalog'));
      await tap(t, find.text('Kronika'));
      await tap(t, find.text('Upravit pramen'));
      await tap(t, find.byTooltip('Přiřadit osoby'));
      await tap(t, find.text('Anna Veselá'));
      t.view.physicalSize = const Size(780, 460);
      await t.pumpAndSettle();
      await tap(t, find.text('Použít'));
      await tap(t, find.text('Uložit'));
      expect(vault.open(vault.current!).people['a']!.media, [mid]);
      expect(t.takeException(), isNull);
    },
  );
}
