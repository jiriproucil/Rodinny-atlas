import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/assistant.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Gemini connectivity sends no family content and translation sends only selected text', () async {
    final methods = <String>[];
    final ai = Gemini(
      'test-token',
      'test-model',
      clientFactory: () => MockClient((req) async {
        expect(req.url.host, 'generativelanguage.googleapis.com');
        expect(req.headers['x-goog-api-key'], 'test-token');
        methods.add(req.method);
        if (req.method == 'GET') {
          expect(req.body, isEmpty);
          return http.Response('{}', 200);
        }
        expect(jsonDecode(req.body)['contents'], [
          {
            'role': 'user',
            'parts': [
              {'text': 'Aus Böhmen'},
            ],
          },
        ]);
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'Z Čech'},
                    ],
                  },
                },
              ],
            }),
          ),
          200,
        );
      }),
    );
    await ai.test();
    expect(await ai.translate('Aus Böhmen', false), 'Z Čech');
    expect(methods, ['GET', 'POST']);
  });
  test(
    'Connector reports HTTP failures without returning the API key',
    () async {
      final ai = Gemini(
        'test-token',
        'test-model',
        clientFactory: () =>
            MockClient((_) async => http.Response('private response', 403)),
      );
      await expectLater(
        ai.test(),
        throwsA(
          isA<HttpException>().having(
            (e) => e.message,
            'message',
            'Gemini HTTP 403',
          ),
        ),
      );
    },
  );
}
