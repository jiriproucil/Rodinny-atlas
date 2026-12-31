import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Atlas _example() => Atlas('Test')
  ..people.addAll({
    for (final name in ['Anna', 'Boris', 'Cyril', 'Dana'])
      name: Person(name, name, ''),
  });

Future<Vault> _start(WidgetTester t, Atlas data) async {
  t.view.physicalSize = const Size(1400, 1150);
  t.view.devicePixelRatio = 1;
  final dir = Directory.systemTemp.createTempSync('atlas-person-1136-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  vault.create(Transfer(data, 'test'));
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  await _tap(t, find.text('Osoby').first);
  await _tap(t, find.widgetWithText(ListTile, 'Cyril'));
  return vault;
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.last);
  await t.pumpAndSettle();
  await t.tap(f.last);
  await t.pumpAndSettle();
}

Future<void> _addParent(WidgetTester t, Atlas a) async {
  await _tap(t, find.byTooltip('Přidat rodiče'));
  await _tap(t, find.text(a.people['Boris']!.pickerLabel));
  await _tap(t, find.text('Anna · 1900'));
  await _tap(t, find.text('biologický vztah'));
}

void main() {
  test('Completing a selected marriage preserves its evidence and child', () {
    for (final date in ['', '1900']) {
      final selected = Family(
        'selected',
        ['Anna'],
        children: {'Cyril': 'unknown'},
        date: date,
        datePhrase: date.isEmpty ? '' : 'v létě',
        marriageAffirmed: true,
      );
      final a = _example()..families.add(selected);
      a.completeParentsForChild(selected, 'Boris', 'Cyril', kind: 'birth');
      expect(a.families.single, same(selected));
      expect(selected.parents, ['Anna', 'Boris']);
      expect(selected.children, {'Cyril': 'birth'});
      expect(selected.marriageAffirmed, isTrue);
      expect(selected.dateLabel, date.isEmpty ? '' : '1900 · v létě');
    }
  });

  testWidgets('Adding a parent cannot move a child to a different union', (
    t,
  ) async {
    final a = _example()
      ..families.addAll([
        Family('first', ['Anna'], date: '1900', children: {'Cyril': 'birth'}),
        Family('second', ['Anna', 'Boris'], date: '1910'),
        Family('third', ['Boris', 'Anna'], date: '1920'),
      ]);
    final vault = await _start(t, a);
    await _addParent(t, a);
    final saved = vault.open(vault.current!);
    expect(saved.families.first.parents, ['Anna', 'Boris']);
    expect(saved.families.first.date, '1900');
    expect(saved.families.first.children, {'Cyril': 'birth'});
    expect(saved.families.skip(1).expand((f) => f.children.keys), isEmpty);
  });

  for (final otherChildren in [true, false]) {
    testWidgets('Preserve the marriage when parentage must stay separate '
        '(other children: $otherChildren)', (t) async {
      final selected = Family(
        'selected',
        ['Anna'],
        date: '1900',
        children: {
          'Cyril': otherChildren ? 'birth' : 'adopted',
          if (otherChildren) 'Dana': 'birth',
        },
      );
      final before = jsonEncode(selected.toJson());
      final a = _example()..families.add(selected);
      final vault = await _start(t, a);
      await _addParent(t, a);
      await _tap(t, find.text('Zrušit'));
      expect(vault.reloadIfChanged(0), isNull);
      await _addParent(t, a);
      await _tap(t, find.text('Uložit samostatně'));
      final saved = vault.open(vault.current!);
      expect(saved.families, hasLength(2));
      expect(jsonEncode(saved.families.first.toJson()), before);
      final separate = saved.families.last;
      expect(separate.parents, ['Boris']);
      expect(separate.children, {'Cyril': 'birth'});
      expect(separate.separateParentage, isTrue);
    });
  }
}
