import 'model.dart';
import 'record_analysis.dart';

class RecordMatch {
  const RecordMatch(this.person, this.score, this.reasons, this.conflicts);
  final Person person;
  final int score;
  final List<String> reasons;
  final List<String> conflicts;
}

final _separators = RegExp(r"[^\p{L}\p{N}]+", unicode: true);
String _key(String text) => fold(text).replaceAll(_separators, ' ').trim();

final _letter = RegExp(r'\p{L}', unicode: true);
String _name(String text) {
  final key = _key(text);
  if (key.length < 2 ||
      !key.contains(_letter) ||
      const {'n n', 'nn', 'neznamy', 'neznama', 'unknown'}.contains(key)) {
    return '';
  }
  return key;
}

// Only full, unqualified dates can distinguish two births in the same year.
// A range, a bound such as BEF, or an unreadable date is not a single year.
typedef _Date = ({int year, int? day, bool approximate});
final _months =
    ('jan feb mar apr may jun jul aug sep oct nov dec '
            'january february march april may june july august september october november december '
            'ledna unora brezna dubna kvetna cervna cervence srpna zari rijna listopadu prosince '
            'leden unor brezen duben kveten cerven cervenec srpen zari rijen listopad prosinec')
        .split(' ');
final _uncertain = RegExp(
  r'^(?:abt|est|cal|ca|cca|circa|asi|okolo|kolem|about)\s+',
);
final _plainYear = RegExp(r'^\d{4}$');

_Date? _date(String text, {bool uncertain = false}) {
  final raw = _key(text);
  final parts = raw.replaceFirst(_uncertain, '').split(' ');
  // Normalizing separators loses the distinction between DD.MM and an
  // ambiguous slash date. Only give an exact match for a recognized spelling.
  final approx =
      uncertain ||
      !(_plainYear.hasMatch(text.trim()) || _fullDate.hasMatch(text.trim()));
  if (parts.length == 1 && parts.single.length == 4) {
    final year = int.tryParse(parts.single);
    if (year != null && year > 0) {
      return (year: year, day: null, approximate: approx);
    }
  }
  if (parts.length != 3) return null;
  final ymd = parts.first.length == 4 && int.tryParse(parts.first) != null;
  final mdy = !ymd && _months.contains(parts.first);
  final year = int.tryParse(ymd ? parts.first : parts.last);
  final day = int.tryParse(ymd ? parts.last : (mdy ? parts[1] : parts.first));
  final monthToken = mdy ? parts.first : parts[1];
  final index = _months.indexOf(monthToken);
  final month = int.tryParse(monthToken) ?? (index < 0 ? 0 : index % 12 + 1);
  if (year == null ||
      year < 1000 ||
      year > 9999 ||
      day == null ||
      month < 1 ||
      month > 12 ||
      day < 1 ||
      day > 31 ||
      DateTime.utc(year, month, day).day != day) {
    return null;
  }
  return (year: year, day: month * 100 + day, approximate: approx);
}

// Only an unambiguous calendar date can refine a plain year or identify
// the same day in a different notation. Never infer the order in 01/02/1902.
final _fullDate = RegExp(
  r'^(?:\d{1,2}\.\s*\d{1,2}\.\s*\d{4}|\d{4}-\d{2}-\d{2}|\d{1,2}\.?\s+[a-zA-Zá-žÁ-Ž]+\s+\d{4}|[a-zA-Zá-žÁ-Ž]+\s+\d{1,2},\s*\d{4})$',
);
_Date? _exactDate(String text) {
  if (!_fullDate.hasMatch(text)) return null;
  final date = _date(text);
  return date == null || date.day == null || date.approximate ? null : date;
}

bool recordRefinesYear(String previous, String next) =>
    _plainYear.hasMatch(previous) &&
    _exactDate(next)?.year.toString() == previous;

/// Calendar sort key (month * 100 + day) for complete, unambiguous dates.
int? recordMonthDay(String text) => _exactDate(text)?.day;

bool recordSameDay(String previous, String next) {
  final date = _exactDate(previous);
  return date != null && date == _exactDate(next);
}

String _place(String text) =>
    text.split(',').map(_key).where((s) => s.isNotEmpty).join(',');

class _Fact {
  _Fact(ScanEvent event)
    : type = event.type,
      date = _date(event.date, uncertain: event.uncertain),
      place = _place(event.place);
  final String type, place;
  final _Date? date;
  bool get vital => type == 'BIRT' || type == 'DEAT';
}

typedef _Evidence = ({
  int score,
  bool distinctive,
  List<String> reasons,
  List<String> conflicts,
});

_Evidence _compare(_Fact scan, Json stored, bool en) {
  String t(String cs, String english) => en ? english : cs;
  final kind = switch (scan.type) {
    'BIRT' => t('Narození', 'Birth'),
    'DEAT' => t('Úmrtí', 'Death'),
    'RESI' => t('Bydliště', 'Residence'),
    'CHR' || 'BAPM' => t('Křest', 'Baptism'),
    'BURI' => t('Pohřeb', 'Burial'),
    'OCCU' => t('Povolání', 'Occupation'),
    _ => t('Událost', 'Event'),
  };
  final reasons = <String>[], conflicts = <String>[];
  final a = scan.date;
  final date = (stored['date'] as String? ?? '').trim();
  final b = _date(date.isEmpty ? stored['datePhrase'] ?? '' : date);
  final place = _place(stored['place'] ?? '');
  final samePlace =
      scan.place.isNotEmpty &&
      place.isNotEmpty &&
      (place == scan.place ||
          place.startsWith('${scan.place},') ||
          scan.place.startsWith('$place,'));
  var score = 0, distinctive = false;
  if (a != null && b != null) {
    final precise = !a.approximate && !b.approximate;
    final days = precise && a.day != null && b.day != null;
    if (a.year == b.year && (!days || a.day == b.day)) {
      final label = days
          ? t('stejné datum', 'same date')
          : t('stejný rok', 'same year');
      reasons.add('$kind · $label');
      score += days ? 30 : (precise ? 16 : 7);
      distinctive = scan.vital && precise && (days || samePlace);
    } else if (precise && scan.vital) {
      conflicts.add('$kind · ${t("jiné datum", "different date")}');
      score -= 24;
    }
  }
  if (samePlace) {
    reasons.add('$kind · ${t("stejné místo", "same place")}');
    score += 10;
  } else if (scan.vital && scan.place.isNotEmpty && place.isNotEmpty) {
    conflicts.add('$kind · ${t("jiné místo", "different place")}');
    score -= 8;
  }
  return (
    score: scan.vital ? score : score.clamp(0, 12),
    distinctive: distinctive,
    reasons: reasons,
    conflicts: conflicts,
  );
}

/// Local suggestions for manual review. The score determines order only.
List<RecordMatch> matchRecordPerson(
  Atlas atlas,
  ScanPerson person, {
  required bool en,
}) {
  String t(String cs, String english) => en ? english : cs;
  final given = _name(person.given);
  final familyName = _name(person.surname);
  final birthName = _name(person.maiden);
  final surnames = {familyName, birthName}..remove('');
  if (given.isEmpty && surnames.isEmpty) return [];
  final facts = [
    for (final e in person.events)
      if (e.include && !isNegatedEvent({'type': e.type, 'value': e.value}))
        _Fact(e),
  ];
  final matches = <RecordMatch>[];
  for (final p in atlas.people.values) {
    final first = _name(p.given);
    final sameGiven = given.isNotEmpty && given == first;
    final partial =
        given.isNotEmpty &&
        first.isNotEmpty &&
        (given.startsWith('$first ') || first.startsWith('$given '));
    final hasGiven = sameGiven || partial;
    // Children of the same family can share a birth date and surname.
    if (!hasGiven && given.isNotEmpty && first.isNotEmpty) continue;
    final surname = _name(p.surname), maiden = _name(p.maiden);
    final sameSurname = surnames.contains(surname);
    final byMaiden = surnames.contains(maiden) && maiden != surname;
    final hasSurname = sameSurname || byMaiden;
    if (!hasGiven && !hasSurname) continue;
    final reasons = <String>[], conflicts = <String>[];
    var score = 0;
    if (hasGiven) {
      reasons.add(
        sameGiven
            ? t('Jméno', 'Given name')
            : t('Část jména', 'Part of given name'),
      );
      score += sameGiven ? 22 : 14;
    }
    if (sameSurname) {
      reasons.add(
        surname == familyName
            ? t('Příjmení', 'Surname')
            : t('Rodné příjmení', 'Maiden name'),
      );
      score += 26;
    }
    if (byMaiden) {
      reasons.add(t('Rodné příjmení', 'Maiden name'));
      score += sameSurname ? 8 : 26;
    }
    if (!hasSurname && surnames.isNotEmpty && surname.isNotEmpty) {
      conflicts.add(t('Jiné příjmení', 'Different surname'));
      score -= 10;
    }
    if (birthName.isNotEmpty && maiden.isNotEmpty && birthName != maiden) {
      conflicts.add(t('Jiné rodné příjmení', 'Different maiden name'));
      score -= 12;
    }
    if (const {'M', 'F'}.contains(person.sex) &&
        const {'M', 'F'}.contains(p.sex) &&
        p.sex != person.sex) {
      conflicts.add(t('Jiné pohlaví', 'Different sex'));
      score -= 18;
    }

    // Compare each pair as a unit. Duplicate mentions must not inflate the
    // score or combine a date from one event with a place from another.
    final best = <String, _Evidence>{};
    for (final fact in facts) {
      for (final e in p.events) {
        if (e['type'] != fact.type || isNegatedEvent(e)) continue;
        final evidence = _compare(fact, e, en);
        final previous = best[fact.type];
        if (previous == null || evidence.score > previous.score) {
          best[fact.type] = evidence;
        }
      }
    }
    if (!(hasGiven && hasSurname) && !best.values.any((e) => e.distinctive)) {
      continue;
    }
    for (final evidence in best.values) {
      score += evidence.score;
      reasons.addAll(evidence.reasons);
      conflicts.addAll(evidence.conflicts);
    }
    matches.add(
      RecordMatch(
        p,
        score.clamp(0, 100),
        reasons.toSet().toList(),
        conflicts.toSet().toList(),
      ),
    );
  }
  matches.sort((a, b) {
    final rank = b.score.compareTo(a.score);
    if (rank != 0) return rank;
    final conflicts = a.conflicts.length.compareTo(b.conflicts.length);
    return conflicts == 0 ? a.person.id.compareTo(b.person.id) : conflicts;
  });
  return matches.take(4).toList();
}
