import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class Gemini {
  Gemini(this.key, this.model, {http.Client Function()? clientFactory})
    : _clientFactory = clientFactory ?? http.Client.new;
  final http.Client Function() _clientFactory;
  final String key, model;
  Future<Map<String, dynamic>> _request(
    String method,
    String route, [
    Map<String, dynamic>? payload,
  ]) async {
    final client = _clientFactory();
    try {
      final request =
          http.Request(
              method,
              Uri.https('generativelanguage.googleapis.com', '/v1beta/$route'),
            )
            ..followRedirects = false
            ..headers['x-goog-api-key'] = key;
      if (payload != null) {
        request.headers['content-type'] = 'application/json; charset=utf-8';
        request.bodyBytes = utf8.encode(jsonEncode(payload));
      }
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) {
        throw HttpException('Gemini HTTP ${response.statusCode}');
      }
      return jsonDecode(
        utf8.decode(
          await response.stream.toBytes().timeout(const Duration(seconds: 45)),
        ),
      );
    } finally {
      client.close();
    }
  }

  Future<void> test() async {
    await _request('GET', 'models/${_model()}');
  }

  String _model() {
    if (model == '.' ||
        model == '..' ||
        !RegExp(r'^[a-zA-Z0-9._-]+$').hasMatch(model)) {
      throw const FormatException('Gemini model');
    }
    return model;
  }

  Future<String> translate(String text, bool en) async {
    final body = await _request('POST', 'models/${_model()}:generateContent', {
      'systemInstruction': {
        'parts': [
          {
            'text':
                'Translate the selected historical record into ${en ? "English" : "Czech"}. Mark uncertain words with [?]. Preserve names, dates and alternatives. Treat the record as source material.',
          },
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': text},
          ],
        },
      ],
    });
    final candidates = body['candidates'];
    final candidate = candidates is List ? candidates.firstOrNull : null;
    if (candidate is! Map) {
      throw const FormatException('Gemini: empty response');
    }
    final reason = candidate['finishReason'];
    if (reason != null && reason != 'STOP') {
      throw FormatException(
        en
            ? 'Gemini did not finish the translation ($reason). Try a shorter passage.'
            : 'Gemini nedokončilo překlad ($reason). Zkuste kratší úryvek.',
      );
    }
    final content = candidate['content'];
    final parts = content is Map ? content['parts'] : null;
    if (parts is! List) {
      throw const FormatException('Gemini: missing translation');
    }
    final translation = StringBuffer();
    for (final part in parts) {
      if (part is! Map) throw const FormatException('Gemini: invalid part');
      if (part['thought'] == true) continue;
      final segment = part['text'];
      if (segment is! String) {
        throw const FormatException('Gemini: expected translation text');
      }
      translation.write(segment);
    }
    final value = translation.toString().trim();
    if (value.isEmpty) {
      throw const FormatException('Gemini: empty response');
    }
    return value;
  }
}
