import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Vault vault;
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-qa-families-192-');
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

  test('a separate link for Dana must not change how Erik is linked', () {
    final a = base()
      ..families.addAll([
        Family('pair', ['Anna', 'Boris'], date: '1990'),
        Family('first', ['Anna'], children: {'Dana': 'birth'}),
        Family(
          'separate',
          ['Boris'],
          children: {'Dana': 'birth'},
          separateParentage: true,
        ),
      ]);
    final id = vault.create(Transfer(a, 'test'));
    final opened = vault.open(id);
    for (final parent in ['Anna', 'Boris']) {
      final edit = PersonRelationships(opened, 'Erik');
      edit.selected[RelativeRole.parent]!.add(parent);
      final updated = edit.buildFamilies();
      opened.families
        ..clear()
        ..addAll(updated);
      vault.save(opened);
    }
    final saved = vault.open(id);
    expect(saved.familyWithParents({'Anna'})!.children['Dana'], 'birth');
    expect(saved.familyWithParents({'Boris'})!.children['Dana'], 'birth');
    expect(saved.familyWithParents({'Anna', 'Boris'})!.children, {
      'Erik': 'birth',
    });
  });

  testWidgets('linking just Anna cannot silently select an unnamed spouse', (
    t,
  ) async {
    final a = base()
      ..families.add(
        Family('first', ['Anna'], date: '1970', children: {'Erik': 'birth'}),
      );
    final id = await show(t, a);
    await tap(t, find.byTooltip('Propojit rodinu'));
    await tap(t, find.text('Rodič'));
    await tap(t, find.text(a.people['Anna']!.pickerLabel));
    expect(find.textContaining('1970'), findsNothing);
    await tap(t, find.widgetWithText(CheckboxListTile, 'Dana'));
    await tap(t, find.text('Uložit (děti: 1)'));
    final saved = vault.open(id);
    expect(saved.families.singleWhere((f) => f.id == 'first').children, {
      'Erik': 'birth',
    });
  });

  testWidgets(
    'taking a sibling’s parents must not select their earlier union',
    (t) async {
      final a = base()
        ..families.addAll([
          Family('first', ['Anna', 'Boris'], date: '1970'),
          Family(
            'second',
            ['Anna', 'Boris'],
            date: '1990',
            children: {'Dana': 'birth'},
          ),
        ]);
      final id = await show(t, a);
      await tap(t, find.text('Přidat osobu'));
      await t.enterText(
        find.widgetWithText(TextFormField, 'Jméno').last,
        'Lída',
      );
      await tap(t, find.text('Rodiče a sourozenci'));
      await tap(t, find.text('Přidat sourozence'));
      await tap(t, find.text(a.people['Dana']!.pickerLabel));
      await tap(t, find.textContaining('Převzít rodiče sourozenců'));
      await tap(t, find.text('Uložit'));
      final saved = vault.open(id);
      final person = saved.search('Lída').single;
      expect(
        saved.families.singleWhere((f) => f.children.containsKey(person)).id,
        'second',
      );
    },
  );

  testWidgets(
    'duplicate event IDs cannot cause a second event to be deleted',
    (t) async {
      final a = base();
      final birth = event('BIRT', '1950');
      final death = event('DEAT', '2010')..['id'] = birth['id'];
      a.people['Dana']!.events.addAll([birth, death]);
      String id;
      try {
        id = await show(t, a);
      } on FormatException {
        return;
      }
      await tap(t, find.text('Osoby').first);
      await tap(t, find.text('Dana'));
      await tap(t, find.byTooltip('Odstranit událost').last);
      await tap(t, find.text('Odstranit'));
      final saved = vault.open(id);
      expect(saved.people['Dana']!.events.map((e) => e['type']), ['BIRT']);
    },
  );

  test('a person cannot be a sibling and direct parent in the editor', () {
    final a = base()
      ..families.add(
        Family(
          'siblings',
          ['Anna'],
          children: {'Dana': 'birth', 'Erik': 'birth'},
        ),
      );
    final edit = PersonRelationships(a, 'Dana');
    expect(edit.sharedParents(), {
      'Erik': {'Anna'},
    });
    edit.selected[RelativeRole.parent]!.add('Erik');
    expect(edit.buildFamilies, throwsA(isA<FamilyLinkConflict>()));
  });

  testWidgets(
    'after unlinking a branch the only visible card stays in frame',
    (t) async {
      t.view.physicalSize = const Size(1400, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final a = Atlas('Line');
      for (var i = 0; i < 20; i++) {
        a.people['p$i'] = Person('p$i', 'Person $i', '');
        if (i > 0) {
          a.families.add(
            Family('f$i', ['p${i - 1}'], children: {'p$i': 'birth'}),
          );
        }
      }
      Future<void> render(Atlas data) async {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TreeView(
                data: data,
                en: false,
                onPerson: (_) {},
                onActions: (_) {},
                onNew: () {},
                onLinkFamily: () {},
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await render(a);
      final state = t.state<TreeViewState>(find.byType(TreeView));
      state.select('p19');
      await t.pumpAndSettle();
      Rect card() => MatrixUtils.transformRect(
        state.camera.value,
        state.plan.points['p19']! & const Size(cardWidth, cardHeight),
      );
      expect((Offset.zero & state.frame).overlaps(card()), isTrue);
      final next = Atlas.read(a.toJson())..families.removeLast();
      await render(next);
      expect(state.focus, 'p19');
      expect(state.plan.points.keys, ['p19']);
      expect(
        (Offset.zero & state.frame).overlaps(card()),
        isTrue,
        reason: 'card ${card()} vs frame ${state.frame}',
      );
    },
  );
}
