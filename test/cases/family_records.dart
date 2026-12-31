import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_relationships.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../backup_fixtures.dart';

void main() {
  late Vault vault;
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('atlas-family-');
    vault = Vault(dir)..setPref('locale', 'cs');
  });
  tearDown(() {
    vault.close();
    dir.deleteSync(recursive: true);
  });

  Atlas family(Iterable<String> names) {
    final atlas = Atlas('Example');
    for (final name in names) {
      atlas.people[name] = Person(name, name, '');
    }
    return atlas;
  }

  Transfer importGed(String records) => readExchange(
    utf8.encode('0 HEAD\n1 GEDC\n2 VERS 7.0\n$records\n0 TRLR\n'),
    'example.ged',
  );
  Set<String> kinds(Atlas atlas, String parent, String child) => {
    for (final f in atlas.families)
      if (f.parents.contains(parent) && f.children.containsKey(child))
        f.children[child]!,
  };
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

  testWidgets('bulk linking respects a new adoptive relationship', (
    t,
  ) async {
    final a = family(['Anna', 'Boris', 'Dana']);
    a.families.add(Family('solo', ['Anna'], children: {'Dana': 'birth'}));
    final id = await show(t, a);
    await tap(t, find.byTooltip('Propojit rodinu'));
    await tap(t, find.text('Rodič'));
    await tap(t, find.text(a.people['Anna']!.pickerLabel));
    await tap(t, find.text('Partner / partnerka'));
    await tap(t, find.text(a.people['Boris']!.pickerLabel));
    await tap(t, find.widgetWithText(CheckboxListTile, 'Dana'));
    await tap(t, find.text('Biologické'));
    await tap(t, find.text('Osvojení'));
    await tap(t, find.text('Uložit (děti: 1)'));
    final saved = vault.open(id);
    expect(kinds(saved, 'Anna', 'Dana'), {'birth'});
    expect(kinds(saved, 'Boris', 'Dana'), {'adopted'});
  });

  testWidgets(
    'linking a child on a profile preserves the other parent’s role',
    (t) async {
      final a = family(['Anna', 'Boris', 'Dana']);
      a.families.addAll([
        Family('solo', ['Anna'], children: {'Dana': 'adopted'}),
        Family('pair', ['Anna', 'Boris']),
      ]);
      final id = await show(t, a);
      await tap(t, find.text('Osoby').first);
      await tap(t, find.text('Boris'));
      await tap(t, find.byTooltip('Přidat dítě'));
      await tap(t, find.text(a.people['Dana']!.pickerLabel));
      await tap(t, find.text('Anna + Boris'));
      await tap(t, find.text('biologický vztah'));
      final saved = vault.open(id);
      expect(kinds(saved, 'Boris', 'Dana'), {'birth'});
      expect(kinds(saved, 'Anna', 'Dana'), {'adopted'});
    },
  );

  test('opening the project preserves unknown parentage', () {
    final input = importGed(
      '0 @A@ INDI\n1 FAMS @FA@\n1 FAMS @PAIR@\n'
      '0 @B@ INDI\n1 FAMS @FB@\n1 FAMS @PAIR@\n'
      '0 @C@ INDI\n1 FAMC @FA@\n2 PEDI ADOPTED\n1 FAMC @FB@\n'
      '0 @FA@ FAM\n1 WIFE @A@\n1 CHIL @C@\n'
      '0 @FB@ FAM\n1 HUSB @B@\n1 CHIL @C@\n'
      '0 @PAIR@ FAM\n1 WIFE @A@\n1 HUSB @B@',
    );
    expect(kinds(input.atlas, 'B', 'C'), {'unknown'});
    final saved = vault.open(vault.create(input));
    vault.save(saved);
    final restored = vault.inspectBackup(vault.backup()).atlas;
    expect(kinds(restored, 'A', 'C'), {'adopted'});
    expect(kinds(restored, 'B', 'C'), {'unknown'});
  });

  testWidgets('the profile enforces the same partner rule as the editor', (
    t,
  ) async {
    final a = family(['Anna', 'Dana']);
    a.families.add(Family('parent', ['Anna'], children: {'Dana': 'birth'}));
    final edit = PersonRelationships(a, 'Dana');
    edit.selected[RelativeRole.partner]!.add('Anna');
    expect(edit.buildFamilies, throwsA(isA<FamilyLinkConflict>()));
    final id = await show(t, a);
    await tap(t, find.text('Osoby').first);
    await tap(t, find.text('Dana'));
    await tap(t, find.byTooltip('Přidat partnera'));
    await tap(t, find.text(a.people['Anna']!.pickerLabel));
    expect(vault.open(id).familyWithParents({'Dana', 'Anna'}), isNull);
  });

  test(
    'import and export remember an affirmed marriage without a date',
    () {
      final input = importGed(
        '0 @A@ INDI\n1 FAMS @F@\n0 @B@ INDI\n1 FAMS @F@\n'
        '0 @F@ FAM\n1 HUSB @A@\n1 WIFE @B@\n1 MARR Y',
      );
      expect(input.warnings, isEmpty);
      final ged = utf8.decode(writeGed(input.atlas, bytes: vault.bytes));
      expect(ged.split('\n'), contains('1 MARR Y'));
    },
  );

  test('GEDCOM 5.5.1 wraps a long note while preserving its text', () {
    final a = family(['Dana']);
    a.people['Dana']!.note = 'a' * 400;
    final bytes = writeGed(a, v7: false, bytes: vault.bytes);
    final lengths = const LineSplitter()
        .convert(utf8.decode(bytes))
        .map((line) => line.runes.length + 1);
    expect(
      readExchange(bytes, 'notes.ged').atlas.people.values.single.note,
      a.people['Dana']!.note,
    );
    expect(lengths.reduce((a, b) => a > b ? a : b), lessThanOrEqualTo(255));
  });

  test(
    'a child below two cross-linked households has a later generation',
    () {
      final a = family(['A', 'B', 'C', 'D', 'E']);
      a.families.addAll([
        Family('a-c', ['A'], children: {'C': 'birth'}),
        Family('b-d', ['B'], children: {'D': 'birth'}),
        Family('a-d', ['A', 'D']),
        Family('b-c', ['B', 'C']),
        Family('c-e', ['C'], children: {'E': 'birth'}),
      ]);
      expect(a.hasAncestryCycle(), isFalse);
      final points = TreePlan(a, null).points;
      expect(points['E']!.dy, greaterThan(points['C']!.dy));
    },
  );

  test('a family with unnamed parents retains its marriage and child', () {
    final input = importGed(
      '0 @C@ INDI\n1 NAME Dana\n1 FAMC @F@\n'
      '0 @F@ FAM\n1 CHIL @C@\n1 MARR\n2 DATE 1980',
    );
    expect(input.warnings, isEmpty);
    expect(input.atlas.families.single.date, '1980');
    final saved = vault.open(vault.create(input));
    expect(saved.families.map((f) => f.date), contains('1980'));
  });

  test('GEDCOM retains the classification and note of a generic event', () {
    final input = importGed(
      '0 @P@ INDI\n1 NAME Dana\n1 EVEN\n2 TYPE Vojenská služba\n'
      '2 DATE 1950\n2 NOTE Ověřeno v kartotéce',
    );
    expect(input.warnings, isEmpty);
    final ged = utf8.decode(writeGed(input.atlas, bytes: vault.bytes));
    expect(
      ged.split('\n'),
      containsAll(['2 TYPE Vojenská služba', '2 NOTE Ověřeno v kartotéce']),
    );
  });
}
