import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
// The low-level page dictionary accepts PdfNum, which pdf.dart does not export.
// ignore: implementation_imports
import 'package:pdf/src/pdf/format/num.dart' show PdfNum;
// PdfGraphics supports BMC, but the ActualText property needs a BDC marker.
// ignore: implementation_imports
import 'package:pdf/src/pdf/obj/object_stream.dart' show PdfObjectStream;

import 'model.dart';
import 'person_style.dart';
import 'tree.dart';

typedef _PdfInput = ({Atlas tree, ByteData regular, ByteData bold});

Future<Uint8List> buildWholeTreePdf(Atlas atlas) async {
  if (atlas.people.isEmpty) throw StateError('The tree has no people.');
  final tree = Atlas(atlas.title)
    ..people.addAll(atlas.people)
    ..families.addAll(atlas.families);
  final (regular, bold) = await (
    rootBundle.load('assets/fonts/PTSerif-Regular.ttf'),
    rootBundle.load('assets/fonts/PTSerif-Bold.ttf'),
  ).wait;
  return compute(_renderTree, (tree: tree, regular: regular, bold: bold));
}

const _background = PdfColor.fromInt(0xfff8f5eb);
const _scheme = ColorScheme.light(
  surface: Color(0xfffffcf4),
  onSurfaceVariant: Color(0xff424941),
);

Future<Uint8List> _renderTree(_PdfInput input) async {
  final plan = TreePlan(input.tree, null);
  var bounds = plan.points.values.first & const Size(cardWidth, cardHeight);
  for (final point in plan.points.values) {
    bounds = bounds.expandToInclude(point & const Size(cardWidth, cardHeight));
  }
  for (final link in plan.familyLines) {
    bounds = bounds.expandToInclude(link.bounds);
  }
  bounds = bounds.inflate(24);
  // PDF caps the MediaBox at 14,400 units. A larger UserUnit lets wide trees
  // keep normal-sized text at 100% zoom without exceeding that limit.
  const pointsPerPixel = .75;
  final scale = math.min(pointsPerPixel, 14400 / bounds.longestSide);
  double x(double sceneX) => (sceneX - bounds.left) * scale;
  double y(double sceneY) => (bounds.bottom - sceneY) * scale;

  final document = PdfDocument();
  PdfInfo(document, title: input.tree.title, creator: 'Rodinný atlas');
  final format = PdfPageFormat(bounds.width * scale, bounds.height * scale);
  final page = PdfPage(document, pageFormat: format);
  if (scale < pointsPerPixel) {
    page.params['/UserUnit'] = PdfNum(math.min(75000, pointsPerPixel / scale));
  }
  final canvas = page.getGraphics();
  final content = (page.contents.single as PdfObjectStream).buf;
  final regular = PdfTtfFont(document, input.regular);
  final bold = PdfTtfFont(document, input.bold);

  canvas
    ..setFillColor(_background)
    ..drawRect(0, 0, format.width, format.height)
    ..fillPath();
  for (final link in plan.familyLines) {
    final ink = PdfColor.fromInt(treeLinkColors[link.colorIndex].toARGB32());
    // The wider background stroke keeps crossings distinct, just as on screen.
    for (final (color, width) in [(_background, 6.8), (ink, 1.8)]) {
      canvas
        ..setStrokeColor(color)
        ..setLineWidth(width * scale);
      for (final (a, b) in link.segments) {
        canvas.drawLine(x(a.dx), y(a.dy), x(b.dx), y(b.dy));
      }
      canvas.strokePath();
    }
    canvas.setFillColor(ink);
    for (final joint in link.joints) {
      canvas
        ..drawEllipse(x(joint.dx), y(joint.dy), 3 * scale, 3 * scale)
        ..fillPath();
    }
  }
  for (final entry in plan.points.entries) {
    final origin = entry.value;
    canvas
      ..saveContext()
      ..setTransform(
        Matrix4.diagonal3Values(scale, scale, 1)
          ..setTranslationRaw(x(origin.dx), y(origin.dy + cardHeight), 0),
      );
    _drawCard(canvas, content, input.tree.people[entry.key]!, regular, bold);
    canvas.restoreContext();
  }
  final stream = PdfStream();
  await document.write(stream);
  return stream.output();
}

final _spaces = RegExp(r'\s+');

// PT Serif has precomposed Czech letters, but lacks some combining marks
// used by imported names. Keep the original text for PDF readers below.
final _decomposed = RegExp(r'[A-Za-z][\u0301\u0308\u030A\u030C]');
const _accents = {
  '\u0301': ('AEIOUYaeiouy', 'ÁÉÍÓÚÝáéíóúý'),
  '\u0308': ('AOUaou', 'ÄÖÜäöü'),
  '\u030A': ('Uu', 'Ůů'),
  '\u030C': ('CDELNRSTZcdelnrstz', 'ČĎĚĽŇŘŠŤŽčďěľňřšťž'),
};

String _printable(String source, PdfFont font, {bool initials = false}) {
  final text = source.replaceAllMapped(_decomposed, (match) {
    final pair = match[0]!;
    final (plain, composed) = _accents[pair[1]]!;
    final index = plain.indexOf(pair[0]);
    return index < 0 ? pair : composed[index];
  });
  if (text.runes.every(font.isRuneSupported)) return text;
  // The font subsetter may fail or substitute an unrelated glyph otherwise.
  return text.runes.map((rune) {
    if (font.isRuneSupported(rune)) return String.fromCharCode(rune);
    return initials
        ? '?'
        : '[U+${rune.toRadixString(16).padLeft(4, '0').toUpperCase()}]';
  }).join();
}

// Keep the full name searchable. Split a long label at the word boundary
// nearest its visual midpoint, then fit the longer line to the card.
List<String> _nameLines(String name, PdfFont font, double width) {
  final words = name.trim().split(_spaces);
  final label = words.join(' ');
  final total = font.stringMetrics(label).advanceWidth;
  if (total * 14 <= width || words.length == 1) return [label];
  final space = font.glyphMetrics(32).advanceWidth;
  var split = 1, prefix = 0.0, difference = double.infinity;
  for (var i = 1; i < words.length; i++) {
    prefix += font.stringMetrics(words[i - 1]).advanceWidth;
    final gap = (total - space - 2 * prefix).abs();
    if (gap < difference) {
      difference = gap;
      split = i;
    }
    prefix += space;
  }
  return [words.take(split).join(' '), words.skip(split).join(' ')];
}

void _drawCard(
  PdfGraphics canvas,
  PdfStream content,
  Person person,
  PdfFont regular,
  PdfFont bold,
) {
  final accent = personAccent(person.sex, _scheme);
  PdfColor tint(double opacity) => PdfColor.fromInt(
    Color.alphaBlend(
      accent.withValues(alpha: opacity),
      _scheme.surface,
    ).toARGB32(),
  );
  canvas
    ..setFillColor(tint(.07))
    ..setStrokeColor(tint(.5))
    ..setLineWidth(1)
    ..drawRRect(0, 0, cardWidth, cardHeight, 10, 10)
    ..fillAndStrokePath(close: true)
    ..setFillColor(tint(.13))
    ..drawEllipse(25, cardHeight / 2, 16, 16)
    ..fillPath();
  final original = person.name.replaceAll(_spaces, ' ');
  final dates = person.years.replaceAll(_spaces, ' ');
  final hasYears = dates != '… – …';
  final name = _printable(original, bold);
  final years = _printable(dates, regular);
  final initials = _printable(person.initials, regular, initials: true);
  final substituted = name != original || years != dates;
  if (substituted) {
    final actual = [original, if (hasYears) dates].join(' ');
    final hex = actual.codeUnits
        .map((unit) => unit.toRadixString(16).padLeft(4, '0'))
        .join();
    content.putString('/Span << /ActualText <FEFF$hex> >> BDC ');
  }
  final metrics = regular.stringMetrics(initials);
  canvas
    ..setFillColor(PdfColor.fromInt(accent.toARGB32()))
    ..drawString(
      regular,
      12,
      initials,
      25 - metrics.advanceWidth * 6,
      cardHeight / 2 - (metrics.top + metrics.bottom) * 6,
    );

  const left = 48.0, width = cardWidth - left - 9;
  final lines = _nameLines(name, bold, width);
  final longest = lines
      .map((s) => bold.stringMetrics(s).maxWidth)
      .reduce(math.max);
  final nameSize = math.min(14.0, width / longest);
  final yearsSize = hasYears
      ? math.min(11.0, width / regular.stringMetrics(years).maxWidth)
      : 0.0;
  final leading = nameSize * 1.15;
  final textHeight = leading * lines.length + (hasYears ? 4 + yearsSize : 0);
  var baseline = (cardHeight + textHeight) / 2 - nameSize * .87;
  canvas.setFillColor(const PdfColor.fromInt(0xff1a201b));
  for (final line in lines) {
    canvas.drawString(bold, nameSize, line, left, baseline);
    baseline -= leading;
  }
  if (hasYears) {
    canvas
      ..setFillColor(PdfColor.fromInt(_scheme.onSurfaceVariant.toARGB32()))
      ..drawString(
        regular,
        yearsSize,
        years,
        left,
        (cardHeight - textHeight) / 2 + yearsSize * .1,
      );
  }
  if (substituted) canvas.markContentEnd();
}
