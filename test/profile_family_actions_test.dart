import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final panel = find.byKey(const ValueKey('person-profile'));
Finder action(String label) =>
    find.descendant(of: panel, matching: find.byTooltip(label));
Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.last);
  await t.pumpAndSettle();
  await t.tap(f.last);
  await t.pumpAndSettle();
}

Future<Vault> start(
  WidgetTester t, {
  bool knownParents = true,
  bool single = false,
}) async {
  final dir = Directory.systemTemp.createTempSync('atlas-family-actions-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  final a = Atlas('Test');
  for (final name in [
    'Anna',
    if (!single) ...['Jan', 'Eva', 'Pavel', 'Ida', 'Lukáš', 'Vít', 'Karel'],
  ]) {
    a.people[name] = Person(name, name, '');
  }
  if (knownParents) {
    a.families.addAll([
      Family(
        'parents',
        ['Jan', 'Eva'],
        children: {'Anna': 'birth', 'Pavel': 'adopted'},
        date: '1898',
      ),
      Family('other', ['Karel'], children: {'Ida': 'birth'}),
      Family('partner', ['Anna', 'Lukáš'], children: {'Vít': 'birth'}),
    ]);
  }
  vault.create(Transfer(a, 'test'));
  t.view
    ..physicalSize = const Size(1440, 980)
    ..devicePixelRatio = 1;
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  t.widget<TreeView>(find.byType(TreeView)).onPerson('Anna');
  await t.pumpAndSettle();
  return vault;
}

Future<void> createSibling(WidgetTester t, String name) async {
  await tap(t, action('Přidat sourozence'));
  await tap(t, find.text('＋ Založit novou osobu'));
  await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), name);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Six compact actions stay together and the first sibling can be added to a one-person project',
    (t) async {
      final vault = await start(t, knownParents: false, single: true);
      const labels = [
        'Propojit rodinu',
        'Příbuzenská cesta',
        'Přidat rodiče',
        'Přidat partnera',
        'Přidat sourozence',
        'Přidat dítě',
      ];
      for (final width in [1440.0, 1024.0, 390.0, 320.0]) {
        t.view.physicalSize = Size(width, 970);
        await t.pumpAndSettle();
        final buttons = [for (final label in labels) t.getRect(action(label))];
        expect(buttons.map((b) => b.center.dy).toSet(), hasLength(1));
        for (var i = 1; i < buttons.length; i++) {
          expect(
            buttons[i].left,
            greaterThanOrEqualTo(buttons[i - 1].right - 0.01),
          );
        }
        expect(buttons.last.right, lessThanOrEqualTo(width));
        expect(buttons.every((b) => b.width >= 39 && b.height >= 40), isTrue);
        if (width == 1440) {
          expect(
            buttons.first.center.dy,
            closeTo(t.getCenter(find.text('Rodina')).dy, 1),
          );
        }
        expect(t.takeException(), isNull);
      }
      await createSibling(t, 'Božena');
      await tap(t, find.text('Uložit'));
      final saved = vault.open(vault.current!);
      expect(saved.siblingsOf('Anna'), {saved.search('Božena').single});
      expect(saved.families.single.siblingGroup, isTrue);
      expect(
        find.descendant(of: panel, matching: find.text('Božena')),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Choosing an existing sibling leaves both sets of recorded parents unchanged',
    (t) async {
      final vault = await start(t);
      Atlas saved() => vault.open(vault.current!);
      final original = saved();
      await tap(t, action('Přidat sourozence'));
      for (final id in ['Anna', 'Pavel', 'Jan', 'Eva', 'Lukáš', 'Vít']) {
        expect(find.text(original.people[id]!.pickerLabel), findsNothing);
      }
      await tap(t, find.text(original.people['Ida']!.pickerLabel));
      final after = saved();
      expect(after.siblingsOf('Anna'), {'Pavel', 'Ida'});
      expect(after.siblingsOf('Ida'), {'Anna'});
      expect(
        after.families.where((f) => !f.siblingGroup).map((f) => f.toJson()),
        original.families.map((f) => f.toJson()),
      );
      expect(after.revision, original.revision + 1);
      expect(
        find.descendant(of: panel, matching: find.text('Ida')),
        findsOneWidget,
      );
      await tap(t, action('Přidat sourozence'));
      expect(find.text(original.people['Ida']!.pickerLabel), findsNothing);
      await tap(t, find.text('Zrušit'));
      expect(saved().revision, after.revision);
    },
  );
  testWidgets(
    'A new sibling can explicitly share parents or leave them unknown and cancellation is atomic',
    (t) async {
      final vault = await start(t);
      Atlas saved() => vault.open(vault.current!);
      final before = saved().revision;
      await createSibling(t, 'Lída');
      await tap(t, find.textContaining('Převzít rodiče sourozenců'));
      await tap(t, find.text('Zrušit'));
      expect(saved().revision, before);
      expect(saved().search('Lída'), isEmpty);
      await createSibling(t, 'Radek');
      await tap(t, find.text('Uložit'));
      final radek = saved().search('Radek').single;
      expect(saved().siblingsOf(radek), {'Anna'});
      expect(
        saved().familyWithParents({'Jan', 'Eva'})!.children.containsKey(radek),
        isFalse,
      );
      await createSibling(t, 'Lída');
      await tap(t, find.textContaining('Převzít rodiče sourozenců'));
      await tap(t, find.text('Uložit'));
      final after = saved();
      final lida = after.search('Lída').single;
      expect(after.familyWithParents({'Jan', 'Eva'})!.children, {
        'Anna': 'birth',
        'Pavel': 'adopted',
        lida: 'birth',
      });
      expect(after.siblingsOf(lida), {'Anna', 'Pavel'});
      expect(after.families.where((f) => f.siblingGroup), hasLength(1));
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Parents entered for a new sibling are not copied onto the open profile',
    (t) async {
      final vault = await start(t, knownParents: false);
      await createSibling(t, 'Tomáš');
      await tap(t, find.text('Přidat rodiče'));
      await tap(t, find.text(Person('Eva', 'Eva', '').pickerLabel));
      await tap(t, find.text('Uložit'));
      final saved = vault.open(vault.current!);
      final brother = saved.search('Tomáš').single;
      expect(saved.familyWithParents({'Eva'})!.children.keys, [brother]);
      expect(saved.siblingsOf(brother), {'Anna'});
      expect(t.takeException(), isNull);
    },
  );
}
