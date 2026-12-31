import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Tree cards show independent crops of a shared photo or initials above the name',
    (t) async {
      final dir = Directory.systemTemp.createTempSync('atlas-tree-portrait-');
      final vault = Vault(dir)..setPref('locale', 'cs');
      addTearDown(() {
        t.view.reset();
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final input = Transfer(Atlas('Test'), 'test');
      final photo = input.attach(
        'Rodina.png',
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+ip1sAAAAASUVORK5CYII=',
        ),
      );
      final people = input.atlas.people;
      people['a'] = Person(
        'a',
        'Anna',
        'Bílá',
        media: [photo],
        portraitId: photo,
        portraitCrop: (x: 0, y: .25, zoom: 2),
      );
      people['b'] = Person(
        'b',
        'Boris',
        'Nový',
        media: [photo],
        portraitId: photo,
        portraitCrop: (x: 1, y: .75, zoom: 3),
      );
      people['c'] = Person('c', 'Cyril', 'Nový');
      input.atlas.families.add(
        Family('f', ['a', 'b'], children: {'c': 'birth'}),
      );
      vault.create(input);
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(1440, 900);
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();

      Finder keyed(String value) => find.byKey(ValueKey(value));
      Finder inCard(String id, Finder child) =>
          find.descendant(of: keyed('tree-card-$id'), matching: child);
      final elapsed = Stopwatch()..start();
      while ([
            'a',
            'b',
          ].any((id) => keyed('tree-portrait-$id').evaluate().isEmpty) &&
          elapsed.elapsed < const Duration(seconds: 6)) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await t.pump(const Duration(milliseconds: 25));
      }

      for (final p in people.values) {
        final name = t.getRect(inCard(p.id, find.text(p.name)));
        final crop = p.portraitCrop;
        if (crop == null) {
          final initials = inCard(p.id, keyed('tree-initials-${p.id}'));
          expect(t.widget<Text>(initials).data, 'CN');
          expect(t.getRect(initials).bottom, lessThanOrEqualTo(name.top));
          continue;
        }
        final photo = inCard(p.id, keyed('tree-portrait-${p.id}'));
        expect(t.widget<RawImage>(photo).image, isNotNull);
        final frame = t.getRect(
          find.ancestor(of: photo, matching: find.byType(ClipOval)).first,
        );
        final image = t.getRect(photo);
        expect(frame.bottom, lessThanOrEqualTo(name.top));
        expect(image.width, closeTo(frame.width * crop.zoom, .01));
        expect(
          image.left,
          closeTo(frame.left - (image.width - frame.width) * crop.x, .01),
        );
        expect(
          image.top,
          closeTo(frame.top - (image.height - frame.height) * crop.y, .01),
        );
      }

      await t.tap(keyed('tree-card-a'));
      await t.pumpAndSettle();
      expect(t.state<TreeViewState>(find.byType(TreeView)).focus, 'a');
      expect(keyed('person-profile'), findsNothing);
      await t.tap(inCard('a', find.byTooltip('Karta osoby')));
      await t.pumpAndSettle();
      expect(keyed('person-profile'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
