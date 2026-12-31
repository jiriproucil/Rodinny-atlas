import 'dart:io';

import 'package:family_atlas/assistant.dart';
import 'package:family_atlas/main.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

const _storage = FlutterSecureStorage();
const _gemini = {'atlas.gemini': 'fake-gemini'};

Future<void> _tap(WidgetTester t, String label) async {
  await t.tap(find.text(label).hitTestable());
  await t.pumpAndSettle();
}

Future<Vault> _settings(WidgetTester t, {String? oldModel}) async {
  FlutterSecureStorage.setMockInitialValues({..._gemini});
  final dir = Directory.systemTemp.createTempSync('atlas-ai-settings-');
  final vault = Vault(dir)..setPref('locale', 'cs');
  addTearDown(() {
    FlutterSecureStorage.setMockInitialValues({});
    t.view.reset();
    vault.close();
    dir.deleteSync(recursive: true);
  });
  vault.create(Transfer(Atlas('Test'), 'test'));
  if (oldModel != null) vault.setPref('gemini.model', oldModel);
  t.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(1440, 1150);
  await t.pumpWidget(AtlasApp(vault));
  await t.pumpAndSettle();
  await _tap(t, 'Nastavení');
  return vault;
}

Future<void> _switch(WidgetTester t, AiProvider provider) async {
  await _tap(t, 'Poskytovatel AI');
  await _tap(
    t,
    provider == AiProvider.custom
        ? 'Vlastní server (OpenAI kompatibilní)'
        : provider.label,
  );
}

Future<void> _setKey(WidgetTester t, String value) async {
  await _tap(t, 'Vložit nebo změnit API klíč');
  final field = t.widget<EditableText>(
    find.descendant(
      of: find.widgetWithText(TextFormField, 'API key'),
      matching: find.byType(EditableText),
    ),
  );
  expect(field.obscureText, isTrue);
  expect(field.controller.text, isEmpty);
  await t.enterText(find.widgetWithText(TextFormField, 'API key'), value);
  await _tap(t, 'Uložit');
}

Future<void> _model(WidgetTester t, String model, {String? base}) async {
  if (base != null) {
    await t.enterText(
      find.widgetWithText(TextFormField, 'Základní adresa API'),
      base,
    );
  }
  await t.enterText(find.widgetWithText(TextFormField, 'Název modelu'), model);
  await _tap(t, 'Uložit');
}

void main() {
  testWidgets(
    'Switching services retains the default Gemini setup and isolates keys and models',
    (t) async {
      final vault = await _settings(t);
      expect(find.text(AiProvider.gemini.label), findsOneWidget);
      expect(find.text(AiProvider.gemini.defaultModel), findsOneWidget);
      await _switch(t, AiProvider.openai);
      expect(vault.pref('ai.provider'), 'openai');
      expect(find.text(AiProvider.openai.defaultModel), findsOneWidget);
      await _tap(t, 'Vybrat model');
      await _model(t, 'test-model-a');
      await _setKey(t, 'fake-openai');

      await _switch(t, AiProvider.claude);
      expect(find.text(AiProvider.claude.defaultModel), findsOneWidget);
      await _setKey(t, 'fake-claude');
      expect(await _storage.readAll(), {
        ..._gemini,
        'atlas.openai': 'fake-openai',
        'atlas.claude': 'fake-claude',
      });

      await _switch(t, AiProvider.openai);
      expect(find.text('test-model-a'), findsOneWidget);
      await _tap(t, 'Odebrat klíč');
      await _tap(t, 'Zrušit');
      expect(await _storage.read(key: 'atlas.openai'), 'fake-openai');
      await _tap(t, 'Odebrat klíč');
      await _tap(t, 'Odebrat');
      expect(await _storage.readAll(), {
        ..._gemini,
        'atlas.claude': 'fake-claude',
      });

      await _switch(t, AiProvider.gemini);
      expect(find.text(AiProvider.gemini.defaultModel), findsOneWidget);
      expect(vault.pref('openai.model'), 'test-model-a');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Each custom API base URL has its own key and keeps the previous Gemini model',
    (t) async {
      const first = 'https://server.example.test/v1';
      const second = 'https://server.example.test/other/v1';
      final firstSlot = AiProvider.custom.keySlot(first);
      final secondSlot = AiProvider.custom.keySlot(second);
      expect(firstSlot, isNot(secondSlot));
      final vault = await _settings(t, oldModel: 'gemini-existing');
      expect(find.text('gemini-existing'), findsOneWidget);
      await _switch(t, AiProvider.custom);
      await _model(t, 'test/photo:1', base: '$first/');
      expect(vault.pref('custom.base'), first);
      await _setKey(t, 'fake-first');

      await _tap(t, 'Vybrat model');
      await _model(t, 'test/photo:2', base: 'http://server.example.test/v1');
      expect(find.textContaining('Zkontrolujte adresu API'), findsOneWidget);
      expect(vault.pref('custom.base'), first);
      expect(vault.pref('custom.model'), 'test/photo:1');
      await _model(t, 'test/photo:2', base: second);
      expect(find.text('$second · test/photo:2'), findsOneWidget);
      expect(await _storage.readAll(), {..._gemini, firstSlot: 'fake-first'});
      await _setKey(t, 'fake-second');
      expect(await _storage.readAll(), {
        ..._gemini,
        firstSlot: 'fake-first',
        secondSlot: 'fake-second',
      });

      await _tap(t, 'Odebrat klíč');
      await _tap(t, 'Odebrat');
      expect(await _storage.readAll(), {..._gemini, firstSlot: 'fake-first'});
      await _switch(t, AiProvider.gemini);
      expect(find.text('gemini-existing'), findsOneWidget);
      await _switch(t, AiProvider.custom);
      expect(find.text('$second · test/photo:2'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
