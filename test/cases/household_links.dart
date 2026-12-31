import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Vault vault;
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-qa-families-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  Atlas base() {
    final a = Atlas('Test');
    for (final n in ['Anna', 'Boris', 'Dana', 'Erik']) {
      a.people[n] = Person(n, n, '');
    }
    return a;
  }

  Future<String> show(WidgetTester t, Atlas a) async {
    t.view.physicalSize = const Size(1400, 1150);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final id = vault.create(Transfer(a, 'test'));
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
    return id;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.last);
    await t.pumpAndSettle();
    await t.tap(f.last);
    await t.pumpAndSettle();
  }

  testWidgets('separate parent family should survive a save', (t) async {
    final a = base()
      ..families.addAll([
        Family('pair', ['Anna', 'Boris'], date: '1990'),
        Family('single', ['Anna'], children: {'Dana': 'birth'}),
      ]);
    final id = await show(t, a);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.text('Dana'));
    await tap(t, find.byTooltip('Přidat rodiče'));
    await tap(t, find.text(a.people['Boris']!.pickerLabel));
    await tap(t, find.text('Samostatná rodičovská vazba'));
    await tap(t, find.text('biologický vztah'));
    final saved = vault.open(id);
    expect(saved.revision, 1);
    expect(saved.familyWithParents({'Anna', 'Boris'})!.children, isEmpty);
    expect(saved.familyWithParents({'Boris'})!.children, {'Dana': 'birth'});
  });

  test(
    'removing a parent must not attach the child to another marriage',
    () {
      final a = base()
        ..families.addAll([
          Family('first', ['Anna'], date: '1970', children: {'Erik': 'birth'}),
          Family(
            'second',
            ['Anna', 'Boris'],
            date: '1990',
            children: {'Dana': 'adopted'},
          ),
        ]);
      final id = vault.create(Transfer(a, 'test'));
      final project = vault.open(id);
      final draft = PersonRelationships(project, 'Dana');
      draft.selected[RelativeRole.parent]!.remove('Boris');
      final families = draft.buildFamilies();
      project.families
        ..clear()
        ..addAll(families);
      vault.save(project);
      final saved = vault.open(id);
      expect(saved.families.singleWhere((f) => f.id == 'first').children, {
        'Erik': 'birth',
      });
      final retained = saved.families.singleWhere(
        (f) => f.children.containsKey('Dana'),
      );
      expect(retained.parents, ['Anna']);
      expect(retained.children['Dana'], 'adopted');
    },
  );

  testWidgets('the family dialog must not make partners siblings', (
    t,
  ) async {
    final a = base()..families.add(Family('pair', ['Anna', 'Boris']));
    final id = await show(t, a);
    await tap(t, find.byTooltip('Propojit rodinu'));
    await tap(t, find.text('Rodič'));
    await tap(t, find.text(a.people['Dana']!.pickerLabel));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Anna'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Boris'));
    await tap(t, find.text('Uložit (děti: 2)'));
    final saved = vault.open(id);
    expect(saved.familyWithParents({'Anna', 'Boris'}), isNotNull);
    expect(saved.siblingsOf('Anna'), isNot(contains('Boris')));
  });

  testWidgets('pressing People a second time keeps the query in sync', (
    t,
  ) async {
    await show(t, base());
    await tap(t, find.text('Osoby').first);
    await t.enterText(find.byType(TextField), 'Dana');
    await t.pumpAndSettle();
    expect(find.text('Boris'), findsNothing);
    await tap(t, find.text('Osoby').first);
    final field = t.widget<EditableText>(find.byType(EditableText));
    expect(
      find.text('Boris').evaluate().isEmpty,
      field.controller.text.isNotEmpty,
    );
  });
}
