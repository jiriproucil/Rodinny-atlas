import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backup_fixtures.dart';

void main() {
  Atlas example() {
    final a = Atlas('Test');
    for (final id in ['a', 'b', 'c', 'd', 'e']) {
      a.people[id] = Person(id, id, '');
    }
    return a;
  }

  Future<(Vault, String)> show(WidgetTester t, Atlas data) async {
    t.view.physicalSize = const Size(1400, 1150);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('atlas-family-ui-');
    final vault = Vault(dir)..setPref('locale', 'cs');
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    final id = vault.create(Transfer(data, 'test'));
    await t.pumpWidget(AtlasApp(vault));
    await t.pumpAndSettle();
    return (vault, id);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f.last);
    await t.pumpAndSettle();
    await t.tap(f.last);
    await t.pumpAndSettle();
  }

  testWidgets('A birth added from the profile preserves a cited denial', (
    t,
  ) async {
    final denied = {
      ...event('BIRT', '1870', 'Praha'),
      'value': 'N',
      'citations': ['ref'],
    };
    final data = example()
      ..sources.add({'id': 'book', 'title': 'Matrika'})
      ..citations.add({'id': 'ref', 'source': 'book', 'page': '12'});
    data.people['a']!.events.add(denied);
    final (vault, id) = await show(t, data);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.widgetWithText(ListTile, 'a'));
    await tap(t, find.byTooltip('Upravit'));
    await t.enterText(
      find.widgetWithText(TextFormField, 'Datum narození (i přibližné)'),
      '1872',
    );
    await tap(t, find.text('Uložit'));
    final person = vault.open(id).people['a']!;
    expect(person.events, hasLength(2));
    expect(person.events.first, denied);
    expect(person.birth!['date'], '1872');
    expect(person.birthPlace, isEmpty);
    expect(person.birth!['citations'], isEmpty);
    expect(person.years, '1872 – …');
  });

  testWidgets('Changing a negated baptism preserves its original citation', (
    t,
  ) async {
    final denied = {
      ...event('BAPM', ''),
      'value': 'N',
      'citations': ['ref'],
    };
    final data = example()
      ..sources.add({'id': 'book', 'title': 'Matrika'})
      ..citations.add({'id': 'ref', 'source': 'book', 'page': '12'});
    data.people['a']!.events.add(denied);
    final (vault, id) = await show(t, data);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.widgetWithText(ListTile, 'a'));
    await tap(t, find.text('Křest · N'));
    await t.enterText(find.widgetWithText(TextFormField, 'Hodnota'), 'Y');
    await tap(t, find.text('Uložit'));
    expect(find.text('Uložit zvlášť'), findsOneWidget);
    await tap(t, find.text('Uložit zvlášť'));
    final events = vault.open(id).people['a']!.events;
    expect(events, hasLength(2));
    expect(events.first, denied);
    expect(events.last['citations'], isEmpty);
    expect(events.last['value'], 'Y');
  });

  testWidgets('A path retains both approved parent and sibling roles', (
    t,
  ) async {
    final data = example()
      ..families.addAll([
        Family('siblings', [], children: {'a': 'unknown', 'b': 'unknown'}),
        Family('parent', ['a'], children: {'b': 'adopted'}),
      ]);
    await show(t, data);
    await tap(t, find.byTooltip('Příbuzenská cesta'));
    for (final id in ['a', 'b']) {
      await tap(t, find.text(data.people[id]!.pickerLabel));
    }
    expect(find.textContaining('Dítě · osvojení'), findsOneWidget);
    expect(find.textContaining('Sourozenci'), findsOneWidget);
  });

  testWidgets('Shared parents also appear alongside a direct parental link', (
    t,
  ) async {
    final data = example()
      ..families.addAll([
        Family('mother', ['a'], children: {'b': 'birth', 'c': 'adopted'}),
        Family('parent', ['b'], children: {'c': 'birth'}),
      ]);
    await show(t, data);
    await tap(t, find.byTooltip('Příbuzenská cesta'));
    for (final id in ['b', 'c']) {
      await tap(t, find.text(data.people[id]!.pickerLabel));
    }
    expect(find.textContaining('Dítě · biologický vztah'), findsOneWidget);
    expect(find.text('Sourozenci · společní rodiče: a'), findsOneWidget);
  });

  testWidgets('Cancel or explicitly approve a new sibling/parent overlap', (
    t,
  ) async {
    final data = example()
      ..families.add(
        Family('mother', ['a'], children: {'c': 'birth', 'd': 'birth'}),
      );
    final (vault, id) = await show(t, data);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.widgetWithText(ListTile, 'c'));
    await tap(t, find.byTooltip('Upravit'));
    await tap(t, find.text('Rodinné vazby'));
    await tap(t, find.text('Rodiče'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'd'));
    await tap(t, find.text('Hotovo'));
    await tap(t, find.text('Uložit'));
    expect(find.text('Sourozenec a rodič zároveň?'), findsOneWidget);
    await tap(t, find.text('Zrušit'));
    expect(vault.reloadIfChanged(0), isNull);
    await tap(t, find.text('Uložit'));
    await tap(t, find.text('Uložit obě vazby'));
    final saved = vault.open(id);
    expect(saved.siblingsOf('c'), contains('d'));
    expect(saved.familyWithParents({'d'})!.children, {'c': 'birth'});
    final unchanged = PersonRelationships(saved, 'c');
    expect(unchanged.newSiblingParents(unchanged.buildFamilies()), isEmpty);
  });

  test(
    'Explicit siblings require review but an ancestry cycle cannot be approved',
    () {
      final a = example()
        ..families.add(
          Family('siblings', [], children: {'c': 'unknown', 'd': 'unknown'}),
        );
      final edit = PersonRelationships(a, 'c');
      edit.selected[RelativeRole.child]!.add('d');
      expect(edit.buildFamilies, throwsA(isA<FamilyLinkConflict>()));
      final approved = edit.buildFamilies(allowSiblingParent: true);
      expect(edit.newSiblingParents(approved), {('c', 'd')});
      edit.selected[RelativeRole.parent]!.add('d');
      expect(
        () => edit.buildFamilies(allowSiblingParent: true),
        throwsA(isA<FamilyLinkConflict>()),
      );
    },
  );

  testWidgets('A single-parent marriage can still be selected deliberately', (
    t,
  ) async {
    final a = example()
      ..families.add(
        Family('first', ['a'], date: '1970', children: {'c': 'birth'}),
      );
    final (vault, id) = await show(t, a);
    await tap(t, find.byTooltip('Propojit rodinu'));
    await tap(t, find.text('Rodič'));
    await tap(t, find.text(a.people['a']!.pickerLabel));
    await tap(t, find.text('Samostatná rodičovská vazba'));
    await tap(t, find.text('Rodina 1 · 1970'));
    await tap(t, find.widgetWithText(CheckboxListTile, 'd'));
    await tap(t, find.text('Uložit (děti: 1)'));
    expect(vault.open(id).families.single.children, {
      'c': 'birth',
      'd': 'birth',
    });
  });

  testWidgets(
    'Choosing two parents manually requires a specific union when ambiguous',
    (t) async {
      final a = example()
        ..families.addAll([
          Family('first', ['a', 'b'], date: '1970'),
          Family('second', ['a', 'b'], date: '1990'),
        ]);
      final (vault, id) = await show(t, a);
      await tap(t, find.text('Přidat osobu'));
      await t.enterText(
        find.widgetWithText(TextFormField, 'Jméno').last,
        'Lída',
      );
      await tap(t, find.text('Rodiče a sourozenci'));
      for (final p in ['a', 'b']) {
        await tap(t, find.text('Přidat rodiče'));
        await tap(t, find.text(a.people[p]!.pickerLabel));
      }
      await tap(t, find.text('Uložit'));
      expect(vault.reloadIfChanged(0), isNull);
      expect(find.textContaining('Vyberte svazek rodičů'), findsOneWidget);
      await tap(
        t,
        find.widgetWithText(DropdownButtonFormField<String>, 'Svazek rodičů'),
      );
      await tap(t, find.text('Rodina 2 · 1990'));
      await tap(t, find.text('Uložit'));
      final saved = vault.open(id);
      final child = saved.search('Lída').single;
      expect(
        saved.families.singleWhere((f) => f.children.containsKey(child)).id,
        'second',
      );
    },
  );

  test(
    'Validate event fields and IDs per person while migrating integer years',
    () {
      final a = example();
      final birth = event('BIRT', '1950')..['id'] = 'same';
      a.people['a']!.events.add(birth);
      a.people['b']!.events.add({...birth});
      a.validate();
      birth['date'] = 1950;
      final migrated = Atlas.read(a.toJson());
      expect(migrated.people['a']!.birth!['date'], '1950');
      expect(birth['date'], 1950);
      birth['date'] = '1950';
      for (final (key, value) in <(String, Object?)>[
        ('id', '  '),
        ('id', null),
        ('type', ''),
        ('type', 42),
        ('date', true),
        ('datePhrase', {}),
        ('place', []),
        ('value', false),
        ('detail', 47),
        ('classification', 42),
        ('occurred', 'Y'),
        ('citations', [1]),
      ]) {
        a.people['a']!.events[0] = {...birth, key: value};
        expect(
          () => Atlas.read(a.toJson()),
          throwsFormatException,
          reason: key,
        );
      }
      a.people['a']!.events
        ..clear()
        ..addAll([
          birth,
          {...birth},
        ]);
      expect(a.validate, throwsFormatException);
    },
  );

  test('Separate families survive edits, reopening and a native backup', () {
    final dir = Directory.systemTemp.createTempSync('atlas-separate-');
    final vault = Vault(dir);
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    final a = example()
      ..families.addAll([
        Family('pair', ['a', 'b'], date: '1990'),
        Family('first', ['a'], children: {'c': 'birth'}),
        Family(
          'second',
          ['b'],
          children: {'c': 'birth'},
          separateParentage: true,
        ),
      ]);
    final id = vault.create(Transfer(a, 'test'));
    final opened = vault.open(id);
    final edit = PersonRelationships(opened, 'c');
    final families = edit.buildFamilies();
    opened.families
      ..clear()
      ..addAll(families);
    vault.save(opened);
    final restored = vault.inspectBackup(vault.backup());
    for (final data in [vault.open(id), vault.open(vault.create(restored))]) {
      expect(data.toJson()['version'], 3);
      expect(data.familyWithParents({'a', 'b'})!.children, isEmpty);
      expect(data.familyWithParents({'a'})!.children, {'c': 'birth'});
      expect(data.familyWithParents({'b'})!.children, {'c': 'birth'});
      expect(data.familyWithParents({'b'})!.separateParentage, isTrue);
    }
  });

  test('An explicitly chosen union can still combine independent links', () {
    final a = example();
    final solo = Family(
      'solo',
      ['a'],
      children: {'c': 'birth'},
      separateParentage: true,
    );
    a.families.add(solo);
    a.completeParentsForChild(solo, 'b', 'c', kind: 'birth');
    expect(solo.parents, ['a', 'b']);
    expect(solo.separateParentage, isFalse);
    expect(a.toJson()['version'], 1);
    expect(
      () => Atlas.read({...a.toJson(), 'version': 99}),
      throwsA(isA<UnsupportedProjectVersion>()),
    );
  });

  testWidgets('Link a family also checks sibling and parent conflicts', (
    t,
  ) async {
    final a = example()
      ..families.add(
        Family('mother', ['a'], children: {'c': 'birth', 'd': 'birth'}),
      );
    final (vault, id) = await show(t, a);
    await tap(t, find.byTooltip('Propojit rodinu'));
    await tap(t, find.text('Rodič'));
    await tap(t, find.text(a.people['d']!.pickerLabel));
    await tap(t, find.widgetWithText(CheckboxListTile, 'c'));
    await tap(t, find.text('Uložit (děti: 1)'));
    await tap(t, find.text('Zrušit'));
    expect(vault.reloadIfChanged(0), isNull);
    await tap(t, find.text('Uložit (děti: 1)'));
    await tap(t, find.text('Uložit obě vazby'));
    final saved = vault.open(id);
    expect(saved.siblingsOf('c'), contains('d'));
    expect(saved.familyWithParents({'d'})!.children, {'c': 'birth'});
  });

  test('Choosing one parent protects only the newly added child', () {
    final other = Family('other', ['b'], children: {'e': 'birth'});
    final chosen = Family('chosen', ['b'], children: {'d': 'birth'});
    final a = example()
      ..families.addAll([
        Family('couple', ['a', 'b']),
        Family('first', ['a'], children: {'c': 'birth'}),
        other,
        chosen,
      ]);
    final before = jsonEncode(other.toJson());
    a.connectFamily(
      {'b'},
      {'c'},
      'birth',
      targetFamily: chosen,
      separateParentage: true,
    );
    a.reconcileParentLinks();
    expect(chosen.children, {'d': 'birth'});
    expect(chosen.separateParentage, isFalse);
    final separate = a.families.singleWhere((f) => f.separateParentage);
    expect(separate.parents, ['b']);
    expect(separate.children, {'c': 'birth'});
    expect(jsonEncode(other.toJson()), before);
    expect(a.familyWithParents({'a', 'b'})!.children, isEmpty);
  });

  test('Single-parent marriages are not anonymous parent links', () {
    final a = example()
      ..families.addAll([
        Family('dated', ['a'], date: '1980', children: {'c': 'birth'}),
        Family(
          'undated',
          ['b'],
          marriageAffirmed: true,
          children: {'c': 'birth'},
        ),
        Family('pair', ['a', 'b'], date: '1990'),
      ]);
    final before = jsonEncode(a.toJson());
    a.reconcileParentLinks();
    expect(jsonEncode(a.toJson()), before);
    final draft = PersonRelationships(a, 'd');
    draft.selected[RelativeRole.parent]!.add('a');
    final families = draft.buildFamilies();
    expect(families.firstWhere((f) => f.id == 'dated').children, {
      'c': 'birth',
    });
    expect(
      families.singleWhere((f) => f.children.containsKey('d')).hasMarriage,
      isFalse,
    );
  });

  test('Splitting a union keeps its children together and preserves kinds', () {
    final a = example()
      ..families.addAll([
        Family('first', ['a'], children: {'e': 'foster'}),
        Family('pair', ['a', 'b'], children: {'c': 'adopted', 'd': 'birth'}),
      ]);
    final edit = PersonRelationships(a, 'a');
    edit.selected[RelativeRole.partner]!.remove('b');
    final result = edit.buildFamilies();
    expect(result.singleWhere((f) => f.id == 'first').children, {
      'e': 'foster',
    });
    for (final parent in ['a', 'b']) {
      final retained = result.singleWhere(
        (f) => f.parents.contains(parent) && f.children.containsKey('c'),
      );
      expect(retained.children, {'c': 'adopted', 'd': 'birth'});
      expect(retained.separateParentage, isTrue);
    }
  });

  test('Existing children block new sibling partnerships across families', () {
    final a = example()
      ..families.addAll([
        Family('pair', ['c', 'd']),
        Family('old', ['a', 'b'], children: {'c': 'birth'}),
        Family('solo', ['e'], children: {'d': 'adopted'}),
      ]);
    final before = jsonEncode(a.toJson());
    final conflict = throwsA(
      isA<FamilyLinkConflict>().having(
        (error) => error.issue,
        'issue',
        FamilyLinkIssue.incompatibleRoles,
      ),
    );
    expect(() => a.connectFamily({'a'}, {'d'}, 'adopted'), conflict);
    expect(
      () => a.completeParentsForChild(a.families.last, 'a', 'd'),
      conflict,
    );
    final edit = PersonRelationships(a, 'd');
    edit.selected[RelativeRole.parent]!.add('a');
    expect(edit.buildFamilies, conflict);
    expect(jsonEncode(a.toJson()), before);
  });

  test('Unrelated edits still work with pre-existing conflicting roles', () {
    final a = example()
      ..families.addAll([
        Family('pair', ['c', 'd']),
        Family('old', ['a', 'b'], children: {'c': 'birth', 'd': 'birth'}),
      ]);
    a.connectFamily({'a', 'b'}, {'e'}, 'adopted');
    expect(a.familyWithParents({'a', 'b'})!.children['e'], 'adopted');
    expect(a.familyWithParents({'c', 'd'}), isNotNull);
  });

  test('Journal entries require distinct nonblank string IDs', () {
    for (final invalid in [null, '', '  ', 1, 'entry']) {
      final a = example()
        ..journal.addAll([
          {'id': 'entry', 'title': 'First'},
          {'id': invalid, 'title': 'Second'},
        ]);
      expect(a.validate, throwsFormatException);
      expect(() => Atlas.read(a.toJson()), throwsFormatException);
    }
  });
}
