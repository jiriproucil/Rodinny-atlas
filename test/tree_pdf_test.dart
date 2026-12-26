import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/model.dart';
import 'package:family_atlas/tree.dart';
import 'package:family_atlas/tree_pdf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Size _pageSize(String pdf) {
  final box = RegExp(
    r'/MediaBox\s*\[\s*0(?:\.0+)?\s+0(?:\.0+)?\s+([\d.]+)\s+([\d.]+)',
  ).firstMatch(pdf)!;
  return Size(double.parse(box[1]!), double.parse(box[2]!));
}

// Read the page's drawing stream separately from the binary font streams.
String _pageCommands(String pdf) {
  final id = RegExp(r'/Contents\s+(\d+) 0 R').firstMatch(pdf)![1]!;
  final header = RegExp(
    '^$id 0 obj\\s*<<([^>]*)>>\\s*stream\\r?\\n',
    multiLine: true,
  ).firstMatch(pdf)!;
  final dict = header[1]!;
  final length = int.parse(RegExp(r'/Length\s+(\d+)').firstMatch(dict)![1]!);
  final bytes = pdf.substring(header.end, header.end + length).codeUnits;
  return latin1.decode(
    dict.contains('/FlateDecode') ? zlib.decode(bytes) : bytes,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'An oversized tree fits on one vector page with embedded text',
    () async {
      final atlas = Atlas('Rozvětvená rodina');
      atlas.people['parent'] = Person('parent', 'Řehoř', 'Čížek');
      final children = <String, String>{};
      for (var i = 0; i < 110; i++) {
        final id = 'c$i';
        atlas.people[id] = Person(id, 'Žofie $i', 'Čížková');
        children[id] = 'birth';
      }
      atlas.families.add(Family('f', ['parent'], children: children));
      expect(TreePlan(atlas, null).size.width, greaterThan(14400));

      final pdf = latin1.decode(await buildWholeTreePdf(atlas));
      expect(pdf, startsWith('%PDF-'));
      expect(RegExp(r'/Type\s*/Page\b').allMatches(pdf), hasLength(1));
      expect(pdf, contains('/FontFile2'));
      expect(pdf, contains('/ToUnicode'));
      expect(pdf, isNot(contains(RegExp(r'/Subtype\s*/Image\b'))));
      final commands = _pageCommands(pdf);
      // Each card has at least two text runs (initials and name).
      expect(
        RegExp(r'\b(?:TJ|Tj)\b').allMatches(commands).length,
        greaterThanOrEqualTo(2 * atlas.people.length),
      );
      expect(
        commands,
        contains(RegExp(r'\bS\b')),
        reason: 'vector family links',
      );
      final page = _pageSize(pdf);
      expect(page.width, lessThanOrEqualTo(14400));
      expect(page.width / page.height, greaterThan(25));
      final unit = RegExp(r'/UserUnit\s+([\d.]+)').firstMatch(pdf);
      expect(double.parse(unit![1]!), greaterThan(1));
    },
  );
}
