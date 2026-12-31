import 'dart:convert';

import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/assistant.dart';
import 'package:family_atlas/exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test(
    'An incomplete translation must not be returned as a normal result',
    () async {
      final gemini = Gemini(
        'mock',
        'test-model',
        clientFactory: () => MockClient(
          (_) async => http.Response(
            jsonEncode({
              'candidates': [
                {
                  'finishReason': 'MAX_TOKENS',
                  'content': {
                    'parts': [
                      {'text': 'On the first day of'},
                    ],
                  },
                },
              ],
            }),
            200,
          ),
        ),
      );
      await expectLater(gemini.translate('Test', true), throwsA(anything));
    },
  );

  test('A proposal cannot negate a dated death by filling value with N', () {
    final a = demonstration(false);
    final p = a.people['p4']!;
    expect(p.isDeceased, isTrue);
    expect(p.death!['date'], '1954');
    expect(
      () => prepareProposal(a, 'A', {
        'projectId': 'A',
        'personId': p.id,
        'revision': a.revision,
        'event': {'id': p.death!['id'], 'type': 'DEAT', 'value': 'N'},
        'citation': {'id': 'c1'},
      }),
      throwsFormatException,
      reason: 'Existing dated death must not become a negated event.',
    );
  });

  test('A proposal must check the existing year in a GEDCOM date phrase', () {
    final a = readExchange(
      utf8.encode('''
0 HEAD
1 GEDC
2 VERS 7.0
0 @I1@ INDI
1 NAME Anna /Test/
1 BIRT
2 DATE
3 PHRASE 12. 3. 1877
0 TRLR
'''),
      'person.ged',
    ).atlas;
    final p = a.people.values.single;
    expect(p.birth!['datePhrase'], '12. 3. 1877');
    expect(p.years, '1877 – …');
    expect(
      () => prepareProposal(a, 'A', {
        'projectId': 'A',
        'personId': p.id,
        'revision': a.revision,
        'event': {'id': p.birth!['id'], 'type': 'BIRT', 'date': '1901'},
        'citation': {
          'source': {'title': 'Test'},
          'page': '19',
        },
      }),
      throwsFormatException,
      reason: 'Conflicting dates should be reviewed as a finding.',
    );
  });

  Future<TreeViewState> showTree(WidgetTester t, Atlas a, Size size) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetPhysicalSize);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TreeView(
            data: a,
            en: false,
            onPerson: (_) {},
            onActions: (_) {},
            onLinkFamily: () {},
            onNew: () {},
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    return t.state<TreeViewState>(find.byType(TreeView));
  }

  testWidgets('Back restores the camera even when the branch title wraps', (
    t,
  ) async {
    final atlas = demonstration(false);
    atlas.people['p4']!.given = 'Anna Marie Terezie Karolína Magdalena Josefa';
    final tree = await showTree(t, atlas, const Size(860, 710));
    tree.move(1.7, const Offset(350, 240));
    await t.pumpAndSettle();
    final before = tree.camera.value.clone();
    final frame = tree.frame;
    tree.select('p4');
    await t.pumpAndSettle();
    expect(tree.frame.height, lessThan(frame.height));
    tree.back();
    await t.pumpAndSettle();
    expect(tree.frame, frame);
    expect(tree.focus, isNull);
    expect(tree.camera.value, before);
  });

  testWidgets('Long date wording fits within the person card', (t) async {
    final a = Atlas('Test')
      ..people['a'] = Person(
        'a',
        'Anna Marie',
        'Novotná',
        events: [
          event(
            'BIRT',
            'asi koncem devatenáctého století podle rodinné kroniky',
          ),
        ],
      );
    await showTree(t, a, const Size(1100, 710));
    expect(t.takeException(), isNull);
  });
}
