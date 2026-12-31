import 'dart:io';

import 'package:family_atlas/forms.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target.last);
  await t.pumpAndSettle();
  await t.tap(target.last);
  await t.pumpAndSettle();
}

Future<Vault> _start(WidgetTester t, Atlas data, Size size) async {
  final dir = Directory.systemTemp.createTempSync('atlas-people-1152-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  vault.create(Transfer(data, 'test'));
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  return vault;
}

void main() {
  testWidgets('Person picker keeps search text across keyboard changes', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(870, 400);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    final choice = choose(
      t.element(find.byType(Scaffold)),
      (cs, _) => cs,
      'Najít osobu',
      {'a': 'Anna', 'b': 'Boris'},
      search: true,
    );
    await t.pumpAndSettle();
    final field = find.byType(TextField);
    await t.enterText(field, 'bo');
    t.view.viewInsets = const FakeViewPadding(bottom: 220);
    await t.pumpAndSettle();
    expect(find.text('bo'), findsOneWidget);
    expect(find.text('Anna'), findsNothing);
    expect(find.text('Boris').hitTestable(), findsOneWidget);
    expect(t.testTextInput.isVisible, isTrue);
    await t.enterText(field, 'ann');
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('ann'), findsOneWidget);
    await _tap(t, find.text('Anna'));
    expect(await choice, 'a');
  });

  testWidgets('Adding a sibling preserves an unnamed adoptive family', (
    t,
  ) async {
    final family = Family(
      'adoption',
      [],
      children: {'b': 'adopted'},
      unnamedParents: true,
    );
    final data = Atlas('Test')
      ..people['a'] = Person('a', 'Anna', '')
      ..people['b'] = Person('b', 'Boris', '')
      ..families.add(family);
    final vault = await _start(t, data, const Size(1200, 900));
    await _tap(t, find.text('Přidat osobu'));
    await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'Eva');
    await _tap(t, find.text('Rodiče a sourozenci'));
    await _tap(t, find.text('Přidat rodiče'));
    await _tap(t, find.text(data.people['a']!.pickerLabel));
    await _tap(t, find.text('Přidat sourozence'));
    await _tap(t, find.text(data.people['b']!.pickerLabel));
    await _tap(t, find.text('Uložit'));
    final saved = vault.open(vault.current!);
    final eva = saved.search('Eva').single;
    expect(saved.siblingsOf(eva), {'b'});
    expect(
      saved.families.firstWhere((f) => f.id == family.id).toJson(),
      family.toJson(),
    );
    expect(saved.familyWithParents({'a'})!.children, {eva: 'birth'});
  });

  testWidgets('A landscape phone opens a compact, editable profile', (t) async {
    final data = Atlas('Test')
      ..people['a'] = Person('a', 'Anna', '')
      ..people['b'] = Person('b', 'Boris', '');
    final vault = await _start(t, data, const Size(870, 400));
    await _tap(t, find.byTooltip('Nabídka'));
    await _tap(t, find.text('Osoby'));
    await _tap(t, find.widgetWithText(ListTile, 'Anna'));
    final profile = find.byKey(const ValueKey<String>('person-profile'));
    expect(profile, findsOneWidget);
    expect(find.byTooltip('Kopírovat kartu').hitTestable(), findsOneWidget);
    await _tap(t, find.byTooltip('Upravit'));
    await t.enterText(find.widgetWithText(TextFormField, 'Jméno'), 'Ana');
    await _tap(t, find.text('Rodinné vazby'));
    await _tap(t, find.text('Rodiče'));
    await t.enterText(find.widgetWithText(TextField, 'Hledat osobu'), 'bor');
    t.view.viewInsets = const FakeViewPadding(bottom: 220);
    await t.pumpAndSettle();
    expect(find.text('bor'), findsOneWidget);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    await _tap(t, find.widgetWithText(CheckboxListTile, 'Boris'));
    await _tap(t, find.text('Hotovo'));
    await _tap(t, find.text('Uložit'));
    final saved = vault.open(vault.current!);
    expect(saved.people['a']!.given, 'Ana');
    expect(saved.familyWithParents({'b'})!.children, {'a': 'birth'});
    t.view.physicalSize = const Size(400, 870);
    await t.pumpAndSettle();
    expect(find.byTooltip('Kopírovat kartu').hitTestable(), findsOneWidget);
    await _tap(t, find.byTooltip('Zavřít'));
    expect(profile, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'Link a family keeps the child search active above a landscape keyboard',
    (t) async {
      final data = Atlas('Test')
        ..people['a'] = Person('a', 'Anna', '')
        ..people['b'] = Person('b', 'Boris', '')
        ..people.addAll({
          for (var i = 0; i < 9; i++) 'p$i': Person('p$i', 'Test $i', ''),
        });
      final vault = await _start(t, data, const Size(870, 400));
      await _tap(t, find.byTooltip('Možnosti rodokmenu'));
      await _tap(t, find.text('Propojit rodinu'));
      await _tap(t, find.text('Rodič'));
      await _tap(t, find.text(data.people['a']!.pickerLabel));
      final search = find.widgetWithText(TextField, 'Hledat dítě');
      await _tap(t, search);
      await t.enterText(search, 'bor');
      t.view.viewInsets = const FakeViewPadding(bottom: 220);
      await t.pumpAndSettle();
      expect(t.testTextInput.isVisible, isTrue);
      expect(search.hitTestable(), findsOneWidget);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      expect(find.text('bor'), findsOneWidget);
      await _tap(t, find.widgetWithText(CheckboxListTile, 'Boris'));
      await _tap(t, find.text('Uložit (děti: 1)'));
      expect(vault.open(vault.current!).families.single.children, {
        'b': 'birth',
      });
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
