import 'model.dart';

/// Keep list responses small even when a project has thousands of records.
Json agentPage<T>(
  Atlas atlas,
  String projectId,
  String key,
  Iterable<T> items,
  Json Function(T) summarize, {
  required int limit,
  required int offset,
}) {
  if (limit < 1 || limit > 100 || offset < 0) {
    throw const FormatException('Expected limit 1..100 and offset >= 0');
  }
  final page = <Json>[];
  var total = 0;
  for (final item in items) {
    if (total >= offset && page.length < limit) page.add(summarize(item));
    total++;
  }
  return {
    'projectId': projectId,
    'projectTitle': atlas.title,
    'revision': atlas.revision,
    'total': total,
    'offset': offset,
    'nextOffset': offset + page.length < total ? offset + page.length : null,
    key: page,
  };
}
