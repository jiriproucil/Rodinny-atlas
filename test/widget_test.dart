import 'dart:io';

import 'package:family_atlas/forms.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/person_style.dart';
import 'package:family_atlas/store.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Cancel or confirm deletion of an inactive local project', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('atlas-projects-');
    final vault = Vault(dir);
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    final family = vault.create(Transfer(Atlas('Rodina'), 'test'));
    final transfer = vault.create(Transfer(Atlas('Windows transfer'), 'test'));
    vault.open(family);
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    Future<void> tap(Finder item) async {
      await tester.tap(item);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Projekty'));
    expect(find.byTooltip('Smazat projekt „Rodina“'), findsNothing);
    expect(() => vault.deleteProject(family), throwsStateError);
    final remove = find.byTooltip('Smazat projekt „Windows transfer“');
    await tap(remove);
    expect(find.text('Smazat projekt „Windows transfer“?'), findsOneWidget);
    await tap(find.text('Zrušit'));
    expect(vault.projects()[transfer], 'Windows transfer');
    await tap(remove);
    await tap(find.text('Smazat'));
    expect(find.text('Windows transfer'), findsNothing);
    expect(find.text('Otevřený projekt'), findsOneWidget);
    expect(vault.projects(), {family: 'Rodina'});
    expect(vault.current, family);
    expect(vault.pref('last'), family);
  });

  testWidgets('Person badges distinguish recorded sex in both themes', (
    tester,
  ) async {
    for (final dark in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: atlasTheme(dark),
          home: Row(
            children: [
              for (final sex in ['F', 'M', 'U', 'X'])
                PersonAvatar(Person(sex, sex, '', sex: sex), (cs, en) => cs),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final badges = tester
          .widgetList<CircleAvatar>(find.byType(CircleAvatar))
          .toList();
      expect(badges.take(3).map((w) => w.backgroundColor).toSet().length, 3);
      expect(badges[3].backgroundColor, badges[2].backgroundColor);
      for (final badge in badges) {
        final ink = badge.foregroundColor!.computeLuminance();
        final fill = badge.backgroundColor!.computeLuminance();
        final contrast = ink > fill
            ? (ink + .05) / (fill + .05)
            : (fill + .05) / (ink + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
      }
    }
  });
  testWidgets(
    'Edit a sourced birth and create a person with a birthplace only',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('atlas-birth-');
      final vault = Vault(dir)..setPref('locale', 'cs');
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final atlas = demonstration(false);
      final birth = atlas.people['p4']!.birth!
        ..addAll({'place': 'Praha', 'detail': 'matrika'});
      final otherBirth = event('BIRT', '1878', 'Tábor');
      atlas.people['p4']!.events.add(otherBirth);
      final project = vault.create(Transfer(atlas, 'test'));
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text('Osoby').first);
      await tester.enterText(find.byType(TextField), 'František');
      await tester.pumpAndSettle();
      await tap(find.text('František Novotný'));
      expect(find.text('Místo narození · Praha'), findsOneWidget);
      await tap(find.byTooltip('Upravit'));
      final place = find.widgetWithText(TextFormField, 'Místo narození');
      expect(tester.widget<TextFormField>(place).controller!.text, 'Praha');
      await tester.enterText(place, 'Brno');
      await tap(find.text('Uložit'));
      expect(find.text('Místo narození · Brno'), findsOneWidget);
      final saved = vault.open(project).people['p4']!;
      expect(saved.birth, {...birth, 'place': 'Brno'});
      expect(saved.events.last, otherBirth);
      await tap(find.byTooltip('Upravit'));
      await tester.enterText(place, '');
      await tap(find.text('Uložit'));
      expect(vault.open(project).people['p4']!.birth, {...birth, 'place': ''});
      await tap(find.byTooltip('Zavřít'));
      await tap(find.text('Přidat osobu'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Jméno'),
        'Žofie',
      );
      await tester.enterText(place, 'Plzeň');
      await tap(find.text('Uložit'));
      final added = vault
          .open(project)
          .people
          .values
          .singleWhere((p) => p.name == 'Žofie');
      expect(added.events.single, containsPair('place', 'Plzeň'));
      expect(added.birth!['date'], '');
      expect(tester.takeException(), isNull);
    },
  );
  for (final compact in [false, true]) {
    testWidgets('Family roles in the person profile (compact=$compact)', (
      tester,
    ) async {
      tester.view.physicalSize = Size(compact ? 360 : 1280, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('atlas-profile-');
      final vault = Vault(dir)..setPref('locale', 'cs');
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });
      final atlas = Atlas('Test');
      for (final name in [
        'Eva',
        'Jan',
        'Lea',
        'Ida',
        'Emil',
        'Petr',
        'Ivo',
        'Dana',
      ]) {
        atlas.people[name] = Person(name, name, '');
      }
      atlas.families.addAll([
        Family('a', ['Jan', 'Lea'], children: {'Eva': 'birth', 'Ida': 'birth'}),
        Family('b', ['Jan'], children: {'Emil': 'adopted'}),
        Family('c', ['Eva', 'Petr'], children: {'Ivo': 'birth'}),
      ]);
      vault.create(Transfer(atlas, 'test'));
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      Future<void> tap(Finder item) async {
        await tester.ensureVisible(item);
        await tester.pumpAndSettle();
        await tester.tap(item);
        await tester.pumpAndSettle();
      }

      if (compact) await tap(find.byTooltip('Nabídka'));
      await tap(find.text('Osoby').first);
      Future<void> open(String name) async {
        await tester.enterText(find.byType(TextField), name);
        await tester.pumpAndSettle();
        await tap(find.widgetWithText(ListTile, name));
      }

      await open('Dana');
      expect(find.text('Neuvedeno'), findsNWidgets(4));
      expect(find.text('Podrobnosti a úpravy vazeb'), findsNothing);
      await tap(find.byTooltip('Zavřít'));
      await open('Eva');
      final panel = find.byKey(const ValueKey('person-profile'));
      Finder inside(Finder item) => find.descendant(of: panel, matching: item);
      final heading = tester.getTopLeft(inside(find.text('Rodina'))).dy;
      final rolesStart = tester.getTopLeft(inside(find.text('Rodiče'))).dy;
      for (final label in const [
        'Přidat rodiče',
        'Přidat partnera',
        'Přidat dítě',
        'Přidat sourozence',
        'Propojit rodinu',
        'Příbuzenská cesta',
      ]) {
        final action = inside(find.byTooltip(label));
        expect(action, findsOneWidget);
        final bounds = tester.getRect(action);
        expect(bounds.center.dy, greaterThan(heading));
        expect(bounds.bottom, lessThan(rolesStart));
      }
      var previous = heading;
      for (final entry in {
        'Rodiče': ['Jan', 'Lea'],
        'Partner / partnerka': ['Petr'],
        'Sourozenci': ['Ida', 'Emil'],
        'Děti': ['Ivo'],
      }.entries) {
        final y = tester.getTopLeft(inside(find.text(entry.key))).dy;
        expect(y, greaterThan(previous));
        previous = y;
        for (final name in entry.value) {
          final relative = inside(
            find.byKey(ValueKey('relative-${entry.key}-$name')),
          );
          expect(
            find.descendant(of: relative, matching: find.text(name)),
            findsOneWidget,
          );
        }
      }
      await tap(find.text('Podrobnosti a úpravy vazeb'));
      expect(find.byTooltip('Upravit vazbu'), findsNWidgets(2));
      await tap(inside(find.text('Jan')));
      expect(inside(find.text('Lea')), findsOneWidget);
      await tap(inside(find.byTooltip('Zpět')));
      expect(inside(find.byTooltip('Upravit vazbu')), findsNWidgets(2));
      expect(inside(find.text('Ivo')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  for (final (compact, viaPath) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    testWidgets(
      'Link two parents and both sons, then find the sibling path (compact=$compact, viaPath=$viaPath)',
      (tester) async {
        tester.view.physicalSize = Size(compact ? 360 : 1280, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final dir = Directory.systemTemp.createTempSync('atlas-family-');
        final vault = Vault(dir)..setPref('locale', 'cs');
        addTearDown(() {
          vault.close();
          dir.deleteSync(recursive: true);
        });
        final a = Atlas('Čtyři osoby');
        for (final name in ['Anna', 'Petr', 'Adam', 'Jan']) {
          a.people[name] = Person(name, name, 'Test');
        }
        final project = vault.create(Transfer(a, 'test'));
        await tester.pumpWidget(AtlasApp(vault));
        await tester.pumpAndSettle();
        Future<void> tap(Finder item) async {
          await tester.ensureVisible(item);
          await tester.pumpAndSettle();
          await tester.tap(item);
          await tester.pumpAndSettle();
        }

        Future<void> pick(String name) =>
            tap(find.text(a.people[name]!.pickerLabel));
        Future<void> relationshipPath() async {
          if (compact) {
            await tap(find.byTooltip('Možnosti rodokmenu'));
            await tap(find.text('Příbuzenská cesta'));
          } else {
            await tap(find.byTooltip('Příbuzenská cesta'));
          }
        }

        if (viaPath) {
          await relationshipPath();
          await pick('Adam');
          await pick('Jan');
          await tap(find.text('Propojit tyto osoby'));
          await tap(find.textContaining('Jsou sourozenci'));
        } else {
          if (compact) {
            await tap(find.byTooltip('Možnosti rodokmenu'));
            await tap(find.text('Propojit rodinu'));
          } else {
            await tap(find.byTooltip('Propojit rodinu'));
          }
        }
        await tap(find.text('Rodič'));
        await pick('Anna');
        await tap(find.text('Partner / partnerka'));
        await pick('Petr');
        Finder checkbox(String name) =>
            find.widgetWithText(CheckboxListTile, '$name Test');
        if (!viaPath) {
          await tap(checkbox('Adam'));
          await tap(checkbox('Jan'));
        }
        await tap(find.text('Uložit (děti: 2)'));
        final stored = vault.open(project);
        expect(stored.people.length, 4);
        expect(stored.families.single.parents, ['Anna', 'Petr']);
        expect(stored.families.single.children, {
          'Adam': 'birth',
          'Jan': 'birth',
        });
        if (!viaPath) {
          await relationshipPath();
          await pick('Adam');
          await pick('Jan');
        }
        expect(find.textContaining('Sourozenci'), findsOneWidget);
        expect(find.textContaining('Anna Test, Petr Test'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final en in [false, true]) {
    testWidgets(
      'Catalogue and research log deletion (${en ? "compact English" : "desktop Czech"})',
      (tester) async {
        tester.view.physicalSize = Size(en ? 360 : 1280, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final dir = Directory.systemTemp.createTempSync('atlas-catalogue-');
        final vault = Vault(dir)..setPref('locale', en ? 'en' : 'cs');
        addTearDown(() {
          vault.close();
          dir.deleteSync(recursive: true);
        });
        final a = demonstration(en);
        a.citations.add({...a.citations.first, 'id': 'extra', 'page': '19'});
        for (final status in ['pending', 'verified']) {
          a.journal.add({
            ...a.journal.first,
            'id': status,
            'title': status,
            'status': status,
          });
        }
        final project = vault.create(Transfer(a, 'test'));
        await tester.pumpWidget(AtlasApp(vault));
        await tester.pumpAndSettle();
        Future<void> tap(Finder item) async {
          await tester.tap(item.hitTestable().first);
          await tester.pumpAndSettle();
        }

        Future<void> navigate(String name) async {
          if (en) await tap(find.byTooltip('Menu'));
          await tap(find.text(name));
        }

        final cancel = find.text(en ? 'Cancel' : 'Zrušit');
        final confirm = find.text(en ? 'Delete' : 'Odstranit');
        await navigate(en ? 'Sources' : 'Prameny');
        final sourceBin = find.byTooltip(
          en ? 'Delete source' : 'Odstranit pramen',
        );
        final book = a.sources.single['title'] as String;
        await tap(sourceBin);
        expect(find.textContaining('$book\n'), findsOneWidget);
        await tap(cancel);
        await tap(find.text(book));
        final citationBin = find.byTooltip(
          en ? 'Delete citation' : 'Odstranit citaci',
        );
        await tap(citationBin);
        await tap(cancel);
        expect(find.text('18'), findsOneWidget);
        await tap(citationBin);
        await tap(confirm);
        expect(find.text('18'), findsNothing);
        expect(find.text('19'), findsOneWidget);
        await tap(sourceBin);
        expect(
          find.textContaining(
            en ? 'Citations to delete: 1' : 'Počet citací ke smazání: 1',
          ),
          findsOneWidget,
        );
        await tap(confirm);
        expect(find.text(book), findsNothing);
        await navigate(en ? 'Research log' : 'Badatelský deník');
        for (final entry in a.journal.reversed) {
          final title = entry['title'] as String;
          final tabLabel = entry['status'] == 'pending'
              ? (en ? 'In progress' : 'Rozpracované')
              : (en ? 'Closed' : 'Uzavřené');
          await tap(find.textContaining('$tabLabel ('));
          await tap(find.text(title));
          final card = find.ancestor(
            of: find.text(title),
            matching: find.byType(Card),
          );
          final bin = find.descendant(
            of: card,
            matching: find.byTooltip(en ? 'Delete entry' : 'Odstranit záznam'),
          );
          await tester.ensureVisible(bin);
          await tester.pumpAndSettle();
          await tap(bin);
          expect(
            find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text(title),
            ),
            findsOneWidget,
          );
          await tap(cancel);
          expect(find.text(title), findsOneWidget);
          await tap(bin);
          await tap(confirm);
          expect(find.text(title), findsNothing);
        }
        final saved = vault.open(project);
        expect(saved.sources, isEmpty);
        expect(saved.citations, isEmpty);
        expect(saved.journal, isEmpty);
        expect(
          saved.people['p4']!.events.first['id'],
          a.people['p4']!.events.first['id'],
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Desktop branch history, person details, search, settings and a new project',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('atlas-ui-'),
          vault = Vault(dir);
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      expect(find.text('Rodina Novotných'), findsOneWidget);
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      expect(tree.plan.points.length, 17);
      final camera = tree.camera.value.clone();
      await tester.tap(find.text('Anežka Králová').first);
      await tester.pumpAndSettle();
      expect(tree.focus, 'p5');
      final last = tree.camera.value.clone();
      await tester.tap(find.byTooltip('Karta osoby').first);
      await tester.pumpAndSettle();
      expect(find.text('Životní události'), findsOneWidget);
      await tester.tap(find.byTooltip('Zavřít'));
      await tester.pumpAndSettle();
      expect(tree.camera.value, last);
      tree.expand('p4');
      await tester.pumpAndSettle();
      expect(tree.expanded, contains('p4'));
      tree.back();
      tree.back();
      await tester.pumpAndSettle();
      expect(tree.camera.value, camera);
      await tester.tap(find.text('Osoby').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Kralova');
      await tester.pumpAndSettle();
      expect(find.text('Anežka Králová'), findsOneWidget);
      final bin = find.byTooltip('Odstranit osobu').hitTestable();
      expect(bin, findsOneWidget);
      await tester.tap(bin);
      await tester.pumpAndSettle();
      expect(find.text('Odstranit osobu?'), findsOneWidget);
      expect(find.textContaining('Anežka Králová\n'), findsOneWidget);
      await tester.tap(find.text('Zrušit'));
      await tester.pumpAndSettle();
      expect(find.text('Anežka Králová'), findsOneWidget);
      await tester.tap(bin);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Odstranit'));
      await tester.pumpAndSettle();
      expect(find.text('Anežka Králová'), findsNothing);
      await tester.tap(find.text('Projekty').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Přidat').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Test Atlas');
      await tester.tap(find.text('Uložit'));
      await tester.pumpAndSettle();
      expect(find.text('Začněte první osobou'), findsOneWidget);
      await tester.tap(find.text('Přidat osobu').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Zdeňka');
      await tester.tap(find.text('Uložit'));
      await tester.pumpAndSettle();
      expect(find.text('Zdeňka'), findsOneWidget);
      await tester.tap(find.text('Nastavení').first);
      await tester.pumpAndSettle();
      expect(find.text(appVersion), findsOneWidget);
      await tester.ensureVisible(find.text(appVersion));
      await tester.pumpAndSettle();
      expect(appAuthor, 'jiriproucil <j.proucil@gmail.com>');
      final author = find.byWidgetPredicate(
        (w) =>
            w is SelectableText &&
            w.data == 'Jiří Proučil <j.proucil@gmail.com>',
      );
      expect(find.text('Autor'), findsOneWidget);
      expect(author, findsOneWidget);
      Scrollable.of(tester.element(find.text(appVersion))).position.jumpTo(0);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Čeština'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English').last);
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('Author'), findsOneWidget);
      expect(author, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Compact phone with drawer, branch navigation and dark theme', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final dir = Directory.systemTemp.createTempSync('atlas-ui-'),
        vault = Vault(dir)
          ..setPref('theme', 'dark')
          ..setPref('locale', 'en');
    addTearDown(() {
      vault.close();
      dir.deleteSync(recursive: true);
    });
    await tester.pumpWidget(AtlasApp(vault));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Projects'));
    await tester.pumpAndSettle();
    expect(find.text('Restore from backup'), findsOneWidget);
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Kralova');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Delete person').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Anežka Králová'));
    await tester.pumpAndSettle();
    final deleteAction = find.text('Delete person').hitTestable();
    expect(deleteAction, findsOneWidget);
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(deleteAction, findsOneWidget);
    await tester.tap(deleteAction);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Anežka Králová'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Collapsing orphaned expanded branch, corrupted project recovery, child filter scroll and event/media management',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final dir = Directory.systemTemp.createTempSync('atlas-fixes-');
      var vault = Vault(dir)..setPref('locale', 'cs');
      addTearDown(() {
        vault.close();
        dir.deleteSync(recursive: true);
      });

      // 1. Corrupted only project opens Projects recovery view instead of bricking app
      final brokenOnly = newId();
      File('${dir.path}/$brokenOnly.atlasdb').writeAsStringSync('not-sqlite');
      vault.setPref('last', brokenOnly);
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      expect(find.text('Projekt nelze otevřít'), findsOneWidget);
      expect(find.text('Obnovit ze zálohy'), findsOneWidget);

      // Creating a healthy project recovers normal operation; next launch skips broken last
      final demoTransfer = Transfer(demonstration(false), 'demo');
      final mid = demoTransfer.attach('portret.png', [137, 80, 78, 71]);
      demoTransfer.atlas.people['p4']!.media.add(mid);
      demoTransfer.atlas.people['p4']!.events.add({
        ...event('OCCU', '1902', 'Kolín'),
        'value': 'Kovář',
      });
      demoTransfer.atlas.people['p4']!.events.add(event('CHR', '1877'));
      final healthyId = vault.create(demoTransfer);
      vault.close();
      vault = Vault(dir)
        ..setPref('locale', 'cs')
        ..setPref('last', brokenOnly);
      await tester.pumpWidget(AtlasApp(vault));
      await tester.pumpAndSettle();
      expect(vault.current, healthyId);

      // 2. Collapsing an intermediate branch also hides its in-laws' remote branch.
      final tree = tester.state<TreeViewState>(find.byType(TreeView));
      tree.select('p0');
      await tester.pumpAndSettle();
      expect(tree.plan.points.keys, contains('p12'));
      tree.expand(
        'p0',
      ); // Start the manual expansion from the immediate family.
      tree.expand('p4');
      tree.expand('p8');
      await tester.pumpAndSettle();
      expect(tree.plan.points.keys, contains('p13'));
      tree.expand('p4');
      await tester.pumpAndSettle();
      expect(tree.expanded, isEmpty);
      expect(tree.plan.points.keys, isNot(contains('p10')));
      expect(tree.plan.points.keys, isNot(contains('p13')));
      tree.back();
      expect(tree.expanded, containsAll(['p4', 'p8']));
      tree.expand('p8');
      await tester.pumpAndSettle();
      expect(tree.plan.points.keys, contains('p10'));
      expect(tree.plan.points.keys, isNot(contains('p13')));
      expect(tester.takeException(), isNull);

      // 3. FamilyLinkDialog child search preserves typed text across ListView scroll
      await tester.tap(find.byTooltip('Propojit rodinu'));
      await tester.pumpAndSettle();
      final childSearch = find.widgetWithText(TextField, 'Hledat dítě');
      await tester.enterText(childSearch, 'Eva');
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(CheckboxListTile, 'Eva Dvořáková'),
        findsOneWidget,
      );
      await tester.enterText(childSearch, 'o');
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, 350));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(childSearch).controller!.text, 'o');
      await tester.tap(find.text('Zrušit'));
      await tester.pumpAndSettle();

      // 4. Event value, CHR translation, unlink citation, delete event, remove attachment
      await tester.tap(find.text('Osoby').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'František');
      await tester.pumpAndSettle();
      await tester.tap(find.text('František Novotný'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).last, const Offset(0, -320));
      await tester.pumpAndSettle();
      expect(find.text('Povolání · Kovář · 1902'), findsOneWidget);
      expect(find.text('Křest · 1877'), findsOneWidget);

      // Unlink citation from František's birth event
      await tester.tap(find.byTooltip('Připojit citaci').first);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Odebrat odkaz'));
      await tester.pumpAndSettle();
      expect(vault.open(healthyId).people['p4']!.birth!['citations'], isEmpty);

      // Delete CHR event
      final christening = demoTransfer.atlas.people['p4']!.events.last;
      expect(christening['type'], 'CHR');
      final deleteChristening = find.descendant(
        of: find.byKey(ValueKey("profile-event-${christening['id']}")),
        matching: find.byTooltip('Odstranit událost'),
      );
      expect(
        tester.getTopLeft(find.text('Křest · 1877')).dy,
        lessThan(tester.getTopLeft(find.text('Povolání · Kovář · 1902')).dy),
      );
      await tester.ensureVisible(deleteChristening);
      await tester.pumpAndSettle();
      await tester.tap(deleteChristening);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Odstranit'));
      await tester.pumpAndSettle();
      expect(find.text('Křest · 1877'), findsNothing);
      expect(find.text('Úmrtí · 1954'), findsOneWidget);

      // Remove attachment from person
      final removeMedia = find.byTooltip('Odebrat z karty osoby');
      await tester.ensureVisible(removeMedia);
      await tester.pumpAndSettle();
      await tester.tap(removeMedia);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Odebrat'));
      await tester.pumpAndSettle();
      expect(find.text('portret.png'), findsNothing);
      await tester.drag(find.byType(ListView).last, const Offset(0, 400));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Zavřít'));
      await tester.pumpAndSettle();

      // 5. Single-step Research log editForm & editForm dropdown fallback
      await tester.tap(find.text('Badatelský deník').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nový zápis'));
      await tester.pumpAndSettle();
      expect(find.text('Výsledek hledání'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Název nebo otázka'),
        'Matrika Kolín',
      );
      await tester.tap(find.text('Uložit'));
      await tester.pumpAndSettle();
      expect(find.text('Matrika Kolín'), findsOneWidget);

      Map<String, String>? dropdownSaved;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  dropdownSaved = await editForm(ctx, (cs, _) => cs, 'Test', [
                    const Field(
                      'sex',
                      'Pohlaví',
                      initial: 'INVALID',
                      choices: {'U': 'Neuvedeno', 'F': 'Žena'},
                    ),
                  ]);
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uložit'));
      await tester.pumpAndSettle();
      expect(dropdownSaved, {'sex': 'U'});
      expect(tester.takeException(), isNull);
    },
  );
}
