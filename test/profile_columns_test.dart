import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The number of events stays the same. Their rendered height determines
  // which column has space for the attachments.
  for (final longEvent in [true, false]) {
    testWidgets(
      longEvent ? 'A tall event places documents beneath the family note' : 'A short event leaves documents on the right, or last on narrow screens',
      (t) async {
        final dir = Directory.systemTemp.createTempSync(
          'atlas-profile-columns-',
        );
        final vault = Vault(dir)..setPref('locale', 'cs');
        addTearDown(() {
          t.view.reset();
          vault.close();
          dir.deleteSync(recursive: true);
        });
        final detail = List.filled(
          longEvent ? 52 : 1,
          'Bydliště v mlýně',
        ).join('\n');
        final atlas = Atlas('Test')
          ..people['a'] = Person(
            'a',
            'Alena',
            'Hájková',
            note: 'Vzpomínka na léto.',
            events: [event('RESI', '1930')..['detail'] = detail],
          );
        vault.create(Transfer(atlas, 'test'));
        t.view
          ..devicePixelRatio = 1
          ..physicalSize = const Size(1440, 1000);
        await t.pumpWidget(AtlasApp(vault));
        await t.pumpAndSettle();
        t.widget<TreeView>(find.byType(TreeView)).onPerson('a');
        await t.pumpAndSettle();

        Rect bounds(String text) => t.getRect(find.text(text));
        final family = bounds('Rodina');
        final events = bounds('Životní události');
        final note = bounds('Poznámka nebo vzpomínka');
        final files = bounds('Fotografie a dokumenty');
        expect(family.left, lessThan(events.left));
        expect(note.left, closeTo(family.left, 1));
        if (longEvent) {
          expect(files.left, closeTo(family.left, 1));
          expect(files.top, greaterThan(note.bottom));
          expect(files.top, lessThan(bounds(detail).bottom));
        } else {
          expect(files.left, closeTo(events.left, 1));
          expect(files.top, greaterThan(bounds(detail).bottom));
          expect(files.top, lessThan(note.top));

          t.view.physicalSize = const Size(520, 850);
          await t.pumpAndSettle();
          var bottom = 0.0;
          for (final label in [
            'Rodina',
            'Životní události',
            'Poznámka nebo vzpomínka',
            'Fotografie a dokumenty',
          ]) {
            final heading = bounds(label);
            expect(heading.left, closeTo(bounds('Rodina').left, 1));
            expect(heading.top, greaterThan(bottom), reason: label);
            bottom = heading.bottom;
          }
        }
        expect(t.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.windows),
    );
  }
}
