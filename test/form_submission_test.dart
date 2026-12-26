import 'dart:async';

import 'package:family_atlas/forms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final cancel in [false, true]) {
    testWidgets(
      cancel
          ? 'cancelling while confirmation is pending discards the save'
          : 'a double tap can only submit the form once',
      (tester) async {
        final decision = Completer<bool>();
        int requests = 0, writes = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => editForm(
                    context,
                    (cs, en) => en,
                    'Edit',
                    const [Field('title', 'Title', initial: 'Original')],
                    confirmSave: (_, _) {
                      requests++;
                      return decision.future;
                    },
                    save: (_) => writes++,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save'));
        await tester.tap(find.text(cancel ? 'Cancel' : 'Save'));
        decision.complete(true);
        await tester.pumpAndSettle();
        expect(requests, 1);
        expect(writes, cancel ? 0 : 1);
        expect(find.text('Open'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
