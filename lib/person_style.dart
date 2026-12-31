import 'package:flutter/material.dart';

import 'forms.dart' show Tr;
import 'model.dart';

Color personAccent(String sex, ColorScheme scheme) {
  final dark = scheme.brightness == Brightness.dark;
  return switch (sex) {
    'F' => dark ? const Color(0xfff4a8c1) : const Color(0xff963959),
    'M' => dark ? const Color(0xff94c6ef) : const Color(0xff285e89),
    _ => scheme.onSurfaceVariant,
  };
}

String personSexLabel(String sex, Tr t) => switch (sex) {
  'F' => t('Žena', 'Female'),
  'M' => t('Muž', 'Male'),
  'X' => t('Jiné', 'Other'),
  _ => t('Pohlaví neuvedeno', 'Sex unspecified'),
};

class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.person, this.t, {this.radius, this.text, super.key});

  final Person person;
  final Tr t;
  final double? radius;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = personAccent(person.sex, scheme);
    return Semantics(
      label: personSexLabel(person.sex, t),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: Color.alphaBlend(
          accent.withValues(alpha: .13),
          scheme.surface,
        ),
        foregroundColor: accent,
        child: Text(
          text ?? person.initials,
          style: radius == 16
              ? const TextStyle(fontFamily: 'AtlasSerif', fontSize: 12)
              : null,
        ),
      ),
    );
  }
}
