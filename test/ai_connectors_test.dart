import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:family_atlas/assistant.dart';
import 'package:family_atlas/record_extraction.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _custom = 'https://service.example/v1';
const _model = 'test-model';
const _key = 'mock-api-key';
const _text = 'Geboren in Böhmen';
const _record = '{"people":[{"id":"a","given":"Žofie"}],"links":[]}';
final _pdf = Uint8List.fromList('%PDF-1.7'.codeUnits);
final _jpeg = Uint8List.fromList([0xff, 0xd8, 0xff, 0xe0, 0, 1]);

http.Response _json(Object body) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), 200);

http.Response _reply(AiProvider provider, String text, {bool cut = false}) =>
    _json(switch (provider) {
      AiProvider.gemini => {
        'candidates': [
          {
            'finishReason': cut ? 'MAX_TOKENS' : 'STOP',
            'content': {
              'parts': [
                {'text': 'internal', 'thought': true},
                {'text': text},
              ],
            },
          },
        ],
      },
      AiProvider.openai => {
        'status': cut ? 'incomplete' : 'completed',
        'output': [
          {'type': 'reasoning'},
          {
            'type': 'message',
            'content': [
              {'type': 'output_text', 'text': text},
            ],
          },
        ],
      },
      AiProvider.claude => {
        'stop_reason': cut ? 'max_tokens' : 'end_turn',
        'content': [
          {'type': 'thinking', 'thinking': 'internal'},
          {'type': 'text', 'text': text},
        ],
      },
      AiProvider.custom => {
        'choices': [
          {
            'finish_reason': cut ? 'length' : 'stop',
            'message': {'role': 'assistant', 'content': text},
          },
        ],
      },
    });

void _checkRequest(
  http.Request req,
  AiProvider provider, {
  bool probe = false,
}) {
  final (base, route) = switch (provider) {
    AiProvider.gemini => (
      'https://generativelanguage.googleapis.com/v1beta',
      'models/$_model:generateContent',
    ),
    AiProvider.openai => ('https://api.openai.com/v1', 'responses'),
    AiProvider.claude => ('https://api.anthropic.com/v1', 'messages'),
    AiProvider.custom => (_custom, 'chat/completions'),
  };
  final models = provider == AiProvider.custom ? 'models' : 'models/$_model';
  expect(req.url.toString(), '$base/${probe ? models : route}');
  expect(req.followRedirects, isFalse);
  expect(req.method, probe ? 'GET' : 'POST');
  expect(req.body, isNot(contains(_key)));
  expect(
    req.headers['x-goog-api-key'],
    provider == AiProvider.gemini ? _key : null,
  );
  expect(req.headers['x-api-key'], provider == AiProvider.claude ? _key : null);
  expect(
    req.headers['authorization'],
    provider == AiProvider.openai || provider == AiProvider.custom
        ? 'Bearer $_key'
        : null,
  );
  if (provider == AiProvider.claude) {
    expect(req.headers['anthropic-version'], isNotEmpty);
  }
  if (probe) expect(req.bodyBytes, isEmpty);
}

void _checkContent(
  http.Request req,
  AiProvider provider, {
  String? mime,
  Uint8List? bytes,
}) {
  _checkRequest(req, provider);
  final body = jsonDecode(req.body);
  if (provider != AiProvider.gemini) expect(body['model'], _model);
  final pdf = mime == 'application/pdf';
  final data = bytes == null ? '' : base64Encode(bytes);
  final uri = 'data:$mime;base64,$data';
  final instruction = bytes == null
      ? contains('Czech')
      : equals(recordPrompt(true));
  final text = bytes == null ? _text : isNotEmpty;
  switch (provider) {
    case AiProvider.gemini:
      expect(body['systemInstruction']['parts'].single['text'], instruction);
      expect(body['contents'].single['parts'], [
        {'text': text},
        if (bytes != null)
          {
            'inlineData': {'mimeType': mime, 'data': data},
          },
      ]);
      if (bytes != null) {
        expect(
          body['generationConfig']['responseMimeType'],
          'application/json',
        );
      }
    case AiProvider.openai:
      expect(body['store'], isFalse);
      expect(body['instructions'], instruction);
      expect(body['input'].single['content'], [
        {'type': 'input_text', 'text': text},
        if (pdf)
          {'type': 'input_file', 'filename': 'record.pdf', 'file_data': uri}
        else if (bytes != null)
          {'type': 'input_image', 'image_url': uri, 'detail': 'high'},
      ]);
      if (bytes != null) expect(body['text']['format']['type'], 'json_object');
    case AiProvider.claude:
      expect(body['system'], instruction);
      expect(body['messages'].single['content'], [
        if (bytes != null)
          {
            'type': pdf ? 'document' : 'image',
            'source': {'type': 'base64', 'media_type': mime, 'data': data},
          },
        {'type': 'text', 'text': text},
      ]);
    case AiProvider.custom:
      expect(body['messages'], [
        {'role': 'system', 'content': instruction},
        {
          'role': 'user',
          'content': bytes == null
              ? _text
              : [
                  {'type': 'text', 'text': text},
                  if (pdf)
                    {
                      'type': 'file',
                      'file': {'filename': 'record.pdf', 'file_data': uri},
                    }
                  else
                    {
                      'type': 'image_url',
                      'image_url': {'url': uri},
                    },
                ],
        },
      ]);
  }
}

void main() {
  for (final provider in AiProvider.values) {
    group(provider.name, () {
      final requests = <http.Request>[];
      setUp(requests.clear);
      AtlasAssistant mock(
        http.Response reply, {
        String key = _key,
        String model = _model,
      }) => AtlasAssistant(
        provider,
        key,
        model,
        base: _custom,
        clientFactory: () => MockClient((req) async {
          requests.add(req);
          return reply;
        }),
      );

      test(
        'Connection check uses a bodyless request to the model endpoint',
        () async {
          const model = {'id': _model};
          await mock(
            _json(
              provider == AiProvider.custom
                  ? {
                      'data': [model],
                    }
                  : model,
            ),
          ).test();
          _checkRequest(requests.single, provider, probe: true);
        },
      );

      test(
        'Translate only the selected text and omit internal reasoning',
        () async {
          const translated = 'Narozen v Čechách';
          final ai = mock(_reply(provider, translated));
          expect(await ai.translate(_text, false), translated);
          _checkContent(requests.single, provider);
        },
      );

      if (provider == AiProvider.gemini) {
        test(
          'Ignore signature-only thinking metadata parts in Gemini replies',
          () async {
            final ai = mock(
              _json({
                'candidates': [
                  {
                    'finishReason': 'STOP',
                    'content': {
                      'parts': [
                        {'text': 'internal', 'thought': true},
                        {'text': 'Narozen v Čechách'},
                        {'thoughtSignature': 'opaque-signature'},
                      ],
                    },
                  },
                ],
              }),
            );
            expect(await ai.translate(_text, false), 'Narozen v Čechách');
          },
        );
      }

      for (final (mime, bytes) in [
        ('application/pdf', _pdf),
        ('image/jpeg', _jpeg),
      ]) {
        test('Send one $mime record and return a proposal', () async {
          final result = await mock(_reply(provider, _record))
              .analyzeRecord(bytes, true);
          expect(result.people.single.given, 'Žofie');
          expect(result.people.single.include, isFalse);
          _checkContent(requests.single, provider, mime: mime, bytes: bytes);
        });
      }

      test(
        'Reject broken, empty and cut-off answers, even with parseable text',
        () async {
          for (final reply in [
            http.Response('not-json $_key', 200),
            _json({'error': _key}),
            _reply(provider, ' '),
            _reply(provider, _record, cut: true),
            _reply(provider, '{"people": ['),
            _reply(
              provider,
              '{"people":[{"id":"p","given":"A","include":true}],"links":[]}',
            ),
          ]) {
            await expectLater(
              mock(reply).analyzeRecord(_pdf, false),
              throwsA(
                isA<FormatException>().having(
                  (e) => e.toString(),
                  'message',
                  isNot(contains(_key)),
                ),
              ),
            );
          }
        },
      );

      test('HTTP errors never echo credentials or record text', () async {
        final response = http.Response.bytes(utf8.encode('$_key $_text'), 403);
        await expectLater(
          mock(response).translate(_text, true),
          throwsA(
            isA<HttpException>().having(
              (e) => e.toString(),
              'message',
              allOf(
                contains('403'),
                isNot(contains(_key)),
                isNot(contains(_text)),
              ),
            ),
          ),
        );
      });

      test(
        'Reject unsafe settings and unknown files before sending data',
        () async {
          final ok = _json({});
          for (final ai in [
            mock(ok, key: 'bad\nkey'),
            mock(ok, model: 'bad?query'),
            if (provider != AiProvider.custom) mock(ok, key: ''),
            if (provider != AiProvider.custom) mock(ok, model: 'other/model'),
          ]) {
            await expectLater(ai.test(), throwsFormatException);
          }
          await expectLater(
            mock(ok).analyzeRecord(Uint8List(4), true),
            throwsFormatException,
          );
          expect(requests, isEmpty);
        },
      );

      if (provider == AiProvider.custom) {
        test(
          'Allow keyless discovery and require the selected model',
          () async {
            final ai = mock(
              _json({
                'data': [
                  {'id': 'another'},
                ],
              }),
              key: '',
            );
            await expectLater(ai.test(), throwsFormatException);
            expect(requests.single.headers['authorization'], isNull);
          },
        );
      }
    });
  }

  test('Check upload size limits before preparing an HTTP client', () async {
    var clients = 0;
    for (final (provider, length, signature) in [
      (AiProvider.openai, maxRecordBytes + 1, _pdf),
      (AiProvider.claude, 7500001, _jpeg),
    ]) {
      final bytes = Uint8List(length)..setAll(0, signature);
      final ai = AtlasAssistant(
        provider,
        _key,
        _model,
        clientFactory: () {
          clients++;
          return MockClient((_) async => _json({}));
        },
      );
      await expectLater(ai.analyzeRecord(bytes, true), throwsFormatException);
    }
    expect(clients, 0);
  });

  test(
    'API credentials are separate for each provider and each custom endpoint',
    () {
      final slots = {
        for (final provider in AiProvider.values) provider.keySlot(_custom),
        AiProvider.custom.keySlot('https://other.example/v1'),
        AiProvider.custom.keySlot('https://service.example/v2'),
      };
      expect(slots, hasLength(AiProvider.values.length + 2));
      expect(slots.join(), isNot(contains('example')));
    },
  );

  test('Accept HTTPS and local HTTP, reject ambiguous or unsafe base URLs', () {
    for (final base in [
      _custom,
      'http://localhost:9000/v1',
      'http://127.0.0.1:8000',
      'http://[::1]:8000',
    ]) {
      expect(aiBaseUrl(' $base/ '), base);
    }
    for (final base in [
      '',
      'service.example',
      'file:///tmp',
      'http://service.example/v1',
      'http://localhost.example',
      Uri(
        scheme: 'https',
        host: 'service.example',
        userInfo: 'user:pass',
      ).toString(),
      'https://user@service.example',
      '$_custom?key=value',
      '$_custom#fragment',
      '$_custom/one%2Ftwo',
      r'https://service.example\path',
    ]) {
      expect(aiBaseUrl(base), isNull, reason: base);
      expect(
        () => AtlasAssistant(AiProvider.custom, _key, _model, base: base),
        throwsFormatException,
      );
    }
  });
}
