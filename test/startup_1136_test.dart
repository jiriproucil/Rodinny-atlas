import 'dart:io';

import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late Vault vault;
  late String fallback, preferred;

  setUp(() {
    root = Directory.systemTemp.createTempSync('atlas-startup-1136-');
    vault = Vault(root)..setPref('locale', 'cs');
    vault.create(Transfer(Atlas('One'), 'test'));
    vault.create(Transfer(Atlas('Two'), 'test'));
    final projects = vault.listProjects();
    fallback = projects.first.id;
    preferred = projects.last.id;
    vault.setPref('last', preferred);
  });
  tearDown(() {
    vault.close();
    root.deleteSync(recursive: true);
  });

  testWidgets(
    'A temporarily missing project is not silently replaced at startup',
    (t) async {
      final database = File('${root.path}/$preferred.atlasdb');
      final offline = database.renameSync('${database.path}.offline');
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      expect(vault.current, fallback);
      expect(vault.pref('last'), preferred);
      expect(
        find.textContaining('Poslední projekt se nepodařilo otevřít'),
        findsOneWidget,
      );

      await t.pumpWidget(const SizedBox());
      offline.renameSync(database.path);
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      expect(vault.current, preferred);
      expect(find.byType(SnackBar), findsNothing);
    },
  );

  testWidgets(
    'Windows matches the saved project ID using file name case rules',
    (t) async {
      vault.setPref('last', preferred.toUpperCase());
      await t.pumpWidget(AtlasApp(vault));
      await t.pumpAndSettle();
      expect(vault.current, preferred);
      expect(vault.pref('last'), preferred);
      expect(find.byType(SnackBar), findsNothing);
    },
    skip: !Platform.isWindows,
  );
}
