import 'agent_page.dart';
import 'model.dart';

bool _matches(String term, Iterable<Object?> fields) =>
    fields.whereType<String>().any((value) => fold(value).contains(term));

Json agentSources(
  Atlas atlas,
  String projectId,
  String query, {
  int limit = 20,
  int offset = 0,
}) {
  final term = fold(query.trim());
  final citations = <String, List<Json>>{};
  for (final citation in atlas.citations) {
    (citations[citation['source']] ??= []).add(citation);
  }
  final media = {for (final file in atlas.media) file['id']: file};
  const fields = ['id', 'title', 'archive', 'ref', 'author', 'abbr'];
  final matches = atlas.sources.where((source) {
    if (term.isEmpty) return true;
    final refs = citations[source['id']] ?? const <Json>[];
    return _matches(term, [
      for (final field in fields) source[field],
      for (final ref in refs)
        for (final field in ['id', 'page', 'url', 'text', 'note']) ref[field],
      for (final record in [source, ...refs])
        for (final id in strings(record['media'])) ...[
          media[id]?['name'],
          media[id]?['caption'],
        ],
    ]);
  });
  return agentPage(
    atlas,
    projectId,
    'sources',
    matches,
    (source) => {
      for (final field in fields)
        if (source[field] != null) field: source[field],
      'citationCount': citations[source['id']]?.length ?? 0,
    },
    limit: limit,
    offset: offset,
  );
}

Json agentSource(
  Atlas atlas,
  String projectId,
  String sourceId, {
  int limit = 20,
  int offset = 0,
}) {
  final source = atlas.sources.where((s) => s['id'] == sourceId).firstOrNull;
  if (source == null) {
    throw FormatException('Pramen nenalezen / Unknown source: $sourceId');
  }
  final mediaIds = strings(source['media']).toSet();
  final links = <String, List<Json>>{};
  final page = agentPage(
    atlas,
    projectId,
    'citations',
    atlas.citations.where((c) => c['source'] == sourceId),
    (citation) {
      mediaIds.addAll(strings(citation['media']));
      final events = links[citation['id']] = <Json>[];
      return {...citation, 'events': events};
    },
    limit: limit,
    offset: offset,
  );
  // Resolve only the requested page, in a single pass over recorded events.
  if (links.isNotEmpty) {
    for (final person in atlas.people.values) {
      for (final event in person.events) {
        for (final id in strings(event['citations']).toSet()) {
          links[id]?.add({
            'personId': person.id,
            'personName': person.name,
            'years': person.years,
            'eventId': event['id'],
            for (final key in ['type', 'date', 'datePhrase', 'place', 'value'])
              if (event[key] != null) key: event[key],
          });
        }
      }
    }
  }
  return {
    ...page,
    'source': source,
    'media': [
      for (final file in atlas.media)
        if (mediaIds.contains(file['id']))
          {
            'id': file['id'],
            'name': file['name'],
            if (file['caption'] != null) 'caption': file['caption'],
          },
    ],
  };
}

Json agentFindings(
  Atlas atlas,
  String projectId,
  String query, {
  int limit = 20,
  int offset = 0,
}) {
  final term = fold(query.trim());
  return agentPage(
    atlas,
    projectId,
    'findings',
    atlas.journal.reversed.where(
      (entry) =>
          term.isEmpty ||
          _matches(term, [
            entry['id'],
            entry['title'],
            entry['subject'],
            entry['date'],
            entry['status'] ?? 'pending',
            entry['note'],
            entry['remarks'],
            for (final file in records(entry['files'])) file['name'],
          ]),
    ),
    (entry) => {
      'id': entry['id'],
      'title': entry['title'] ?? '',
      'subject': entry['subject'] ?? '',
      'date': entry['date'] ?? '',
      'status': entry['status'] ?? 'pending',
      'fileCount': records(entry['files']).length,
    },
    limit: limit,
    offset: offset,
  );
}
