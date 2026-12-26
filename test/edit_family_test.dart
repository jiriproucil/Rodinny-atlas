import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Atlas example() {
  final data = Atlas('Test');
  for (final name in [
    'Eva',
    'Jan',
    'Lea',
    'Ida',
    'Petr',
    'Ivo',
    'Áda',
    'Tea',
    'Mia',
  ]) {
    data.people[name] = Person(name, name, '');
  }
  data.families.addAll([
    Family(
      'parents',
      ['Jan', 'Lea'],
      children: {'Eva': 'adopted', 'Ida': 'birth'},
      date: '1970',
    ),
    Family(
      'couple',
      ['Eva', 'Petr'],
      children: {'Ivo': 'foster'},
      date: '1997',
    ),
    Family(
      'siblings',
      [],
      children: {'Eva': 'unknown', 'Tea': 'unknown', 'Mia': 'unknown'},
    ),
  ]);
  return data;
}

void main() {
  test('Add all roles to an existing person without assigning anyone else a new parent or partner', () {
    final a = example();
    final edit = PersonRelationships(a, 'Áda');
    edit.selected[RelativeRole.parent]!.add('Jan');
    edit.selected[RelativeRole.partner]!.add('Petr');
    edit.selected[RelativeRole.sibling]!.add('Tea');
    edit.selected[RelativeRole.child]!.add('Mia');
    expect(edit.sharedParents().keys.toSet(), {'Eva', 'Ida'});
    final after = edit.buildFamilies();
    a.families
      ..clear()
      ..addAll(after);
    expect(a.siblingsOf('Áda'), {'Eva', 'Ida', 'Tea'});
    expect(a.siblingsOf('Tea'), contains('Áda'));
    expect(PersonRelationships(a, 'Mia').selected[RelativeRole.parent], {
      'Áda',
    });
    expect(PersonRelationships(a, 'Petr').selected[RelativeRole.partner], {
      'Eva',
      'Áda',
    });
    expect(a.familyWithParents({'Eva', 'Petr'})!.date, '1997');
    expect(a.familyWithParents({'Jan'})!.children, {'Áda': 'birth'});
  });

  test('Detach only selected links while preserving other members and child relationship types', () {
    final a = example();
    final edit = PersonRelationships(a, 'Eva');
    final before = a.families.map((f) => f.toJson()).toList();
    expect(edit.buildFamilies().map((f) => f.toJson()), before);
    edit.selected[RelativeRole.parent]!.remove('Lea');
    edit.selected[RelativeRole.child]!.remove('Ivo');
    edit.selected[RelativeRole.sibling]!.remove('Tea');
    final after = edit.buildFamilies();
    expect(a.families.map((f) => f.toJson()), before);
    a.families
      ..clear()
      ..addAll(after);
    expect(a.familyWithParents({'Jan', 'Lea'})!.children, {'Ida': 'birth'});
    expect(a.familyWithParents({'Jan', 'Lea'})!.date, '1970');
    expect(a.familyWithParents({'Jan'})!.children, {'Eva': 'adopted'});
    expect(a.familyWithParents({'Eva', 'Petr'})!.date, '1997');
    expect(a.familyWithParents({'Petr'})!.children, {'Ivo': 'foster'});
    expect(a.siblingsOf('Eva'), {'Mia', 'Ida'});
    expect(a.siblingsOf('Mia'), {'Tea', 'Eva'});
    final invalid = PersonRelationships(a, 'Jan');
    invalid.selected[RelativeRole.parent]!.add('Eva');
    expect(invalid.buildFamilies, throwsA(isA<FamilyLinkConflict>()));
  });

  for (final compact in [false, true]) {
    testWidgets('Edit all four roles on a saved person (compact=$compact)', (
      tester,
    ) async {
      tester.view.physicalSize = Size(compact ? 360 : 1160, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('atlas-edit-family-');
      final vault = Vault(dir)..setPref('locale', 'cs');
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final data = example();
      final project = vault.create(Transfer(data, 'test'));
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();

      Future<void> tap(Finder item) async {
        await tester.ensureVisible(item.last);
        await tester.pumpAndSettle();
        await tester.tap(item.last);
        await tester.pumpAndSettle();
      }

      Future<void> form() async {
        await tap(find.byTooltip('Upravit'));
        await tap(find.text('Rodinné vazby'));
      }

      Future<Finder> person(String search, String name) async {
        await tester.enterText(
          find.widgetWithText(TextField, 'Hledat osobu'),
          search,
        );
        await tester.pumpAndSettle();
        return find.widgetWithText(CheckboxListTile, name);
      }

      Future<void> change(
        String role,
        String name,
        bool before, {
        String? query,
      }) async {
        await tap(find.text(role));
        final tile = await person(query ?? name, name);
        expect(tester.widget<CheckboxListTile>(tile).value, before);
        await tap(tile);
        await tap(find.text('Hotovo'));
      }

      if (compact) await tap(find.byTooltip('Nabídka'));
      await tap(find.text('Osoby').first);
      await tester.enterText(find.byType(TextField), 'Eva');
      await tester.pumpAndSettle();
      await tap(find.widgetWithText(ListTile, 'Eva'));
      await form();
      await change('Partner / partnerka', 'Petr', true);
      await tap(find.text('Zrušit'));
      expect(
        vault.open(project).familyWithParents({'Eva', 'Petr'})!.date,
        '1997',
      );
      await form();
      await tap(find.text('Sourozenci'));
      final derived = tester.widget<CheckboxListTile>(
        await person('Ida', 'Ida'),
      );
      expect(derived.value, true);
      expect(derived.onChanged, isNull);
      await tap(find.text('Zrušit'));
      await change('Rodiče', 'Lea', true);
      await change('Partner / partnerka', 'Petr', true);
      await change('Sourozenci', 'Tea', true);
      await change('Děti', 'Áda', false, query: 'ada');
      await tap(find.text('Uložit'));
      final saved = vault.open(project);
      expect(saved.familyWithParents({'Eva', 'Petr'}), isNull);
      final eva = saved.familiesWithParents({'Eva'}).toList();
      expect(eva, hasLength(2));
      expect(eva.singleWhere((f) => f.separateParentage).children, {
        'Ivo': 'foster',
      });
      expect(eva.singleWhere((f) => !f.separateParentage).children, {
        'Áda': 'birth',
      });
      expect(saved.familyWithParents({'Petr'})!.children, {'Ivo': 'foster'});
      expect(saved.familyWithParents({'Jan'})!.children, {'Eva': 'adopted'});
      expect(saved.siblingsOf('Eva'), {'Mia', 'Ida'});
      await form();
      await tap(find.text('Děti'));
      expect(
        tester.widget<CheckboxListTile>(await person('ada', 'Áda')).value,
        true,
      );
      await tap(find.text('Zrušit'));
      await tap(find.text('Zrušit'));
      expect(tester.takeException(), isNull);
    });
  }
}
