import 'agent_evidence.dart';
import 'agent_exchange.dart';
import 'agent_people.dart';
import 'model.dart';
import 'store.dart';

// One allowlist for positional arguments, bot input and discovery. Root paths,
// file names and write permissions always stay outside the bot's JSON.
class _Query {
  const _Query(
    this.description,
    this.required, {
    this.page = false,
    this.search = false,
    this.depth = false,
  });

  final String description;
  final List<String> required;
  final bool page, search, depth;

  List<String> get optional => [
    if (search) 'query',
    if (depth) 'depth',
    if (page) ...['limit', 'offset'],
  ];
}

const _queries = {
  'projects': _Query('List available project IDs and titles', []),
  'overview': _Query('Count people, families, events and evidence', [
    'projectId',
  ]),
  'search': _Query(
    'Find people by name, birth surname, years or birthplace',
    ['projectId'],
    search: true,
    page: true,
  ),
  'person': _Query(
    'Read a card with relatives, evidence and a proposalTemplate',
    ['projectId', 'personId'],
  ),
  'ancestors': _Query(
    'List direct ancestors and parentage types',
    ['projectId', 'personId'],
    depth: true,
    page: true,
  ),
  'descendants': _Query(
    'List direct descendants and parentage types',
    ['projectId', 'personId'],
    depth: true,
    page: true,
  ),
  'route': _Query('Find a shortest family path with relationship types', [
    'projectId',
    'fromId',
    'toId',
  ]),
  'sources': _Query(
    'Search sources including citation text and file names',
    ['projectId'],
    search: true,
    page: true,
  ),
  'source': _Query(
    'Read a source and its citations with linked people and events',
    ['projectId', 'sourceId'],
    page: true,
  ),
  'findings': _Query(
    'Search the research log, newest entries first',
    ['projectId'],
    search: true,
    page: true,
  ),
  'finding': _Query('Read a research log entry', ['projectId', 'entryId']),
};

const _numbers = {
  'depth': {'default': 3, 'min': 1, 'max': 10},
  'limit': {'default': 20, 'min': 1, 'max': 100},
  'offset': {'default': 0, 'min': 0},
};

Json agentDescription() => {
  'version': appVersion,
  'author': appAuthor,
  'query': 'atlas query - reads one UTF-8 JSON object from stdin. Read only. No shell, network or server required.',
  'example': {'command': 'projects'},
  'commands': {
    for (final entry in _queries.entries)
      entry.key: {
        'description': entry.value.description,
        'required': entry.value.required,
        'optional': entry.value.optional,
      },
  },
  'arguments': {
    'command': 'One command name from commands',
    'ids':
        'Use exact strings from previous results. Check namesakes with person.',
    'query':
        'Optional search text. Omit to list all matches, one page at a time.',
    ..._numbers,
    'pagination': 'Repeat with offset = nextOffset until null. Restart if revision changes.',
  },
  'proposals': {
    'preview': 'atlas preview - validates a proposal without saving.',
    'apply': 'Only atlas apply - saves. Review first, then verify using person or finding.',
    'required': ['projectId', 'revision', 'personId'],
    'event': 'Include type, existing id if applicable, and documented date, place, value or detail.',
    'newEventTypes': agentEventTypes.toList(),
    'citation': 'Required with event. Use id alone, or source (id or title) and page, url, text or note.',
    'finding': 'For conflicting evidence replace event and citation with finding {title, note}.',
    'batch':
        'Use one projectId and revision with changes (1..$maxAgentChanges items containing personId and either event + citation or finding). Atomic.',
  },
};

/// Parse command-line spellings into the same inputs accepted by query -.
Json positionalQuery(List<String> args) {
  final command = args.firstOrNull;
  final spec = _queries[command];
  if (spec == null || args.length <= spec.required.length) {
    throw const FormatException('Invalid arguments. Run atlas --help');
  }
  var index = 1;
  final input = <String, dynamic>{
    'command': command,
    for (final field in spec.required) field: args[index++],
  };
  if (spec.search && index < args.length && !args[index].startsWith('--')) {
    input['query'] = args[index++];
  }
  while (index < args.length) {
    final flag = args[index++];
    if (!flag.startsWith('--') || index >= args.length) {
      throw const FormatException('Expected --option NUMBER. Run atlas --help');
    }
    final key = flag.substring(2);
    if (!_numbers.containsKey(key) || input.containsKey(key)) {
      throw FormatException('Unknown or repeated option: $flag');
    }
    input[key] = int.parse(args[index++], radix: 10);
  }
  return input;
}

/// All commands accepted here use read-only database handles.
Json runAgentQuery(Vault vault, Object? input, {bool positional = false}) {
  if (input is! Json) throw const FormatException('Expected a query object');
  final command = input['command'];
  final spec = _queries[command];
  if (command is! String || spec == null) {
    throw const FormatException('Unknown read command. Run atlas describe');
  }
  for (final field in spec.required) {
    final value = input[field];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Expected non-empty string: $field');
    }
  }
  for (final field in input.keys) {
    if (field == 'command' || spec.required.contains(field)) continue;
    if (!spec.optional.contains(field)) {
      throw FormatException('Unknown field: $command.$field');
    }
    final value = input[field], range = _numbers[field];
    if (range == null) {
      if (value is! String) throw FormatException('Expected text: $field');
    } else if (value is! int ||
        value < range['min']! ||
        range['max'] != null && value > range['max']!) {
      throw FormatException('Invalid integer: $field. Run atlas describe');
    }
  }
  if (command == 'projects') {
    return {
      'lastProjectId': vault.pref('last'),
      'projects': [
        for (final p in vault.projects().entries)
          {'id': p.key, 'title': p.value},
      ],
    };
  }
  final project = input['projectId'] as String;
  final atlas = vault.open(project, remember: false, readOnly: true);
  final query = input['query'] as String? ?? '';
  int number(String key) => input[key] ?? _numbers[key]!['default']!;
  final limit = number('limit'), offset = number('offset');
  switch (command) {
    case 'overview':
      return agentOverview(atlas, project);
    case 'search':
      // Older scripts expect all matches when passing a name without flags.
      if (positional &&
          input.containsKey('query') &&
          !input.containsKey('limit') &&
          !input.containsKey('offset')) {
        return {
          'projectId': project,
          'revision': atlas.revision,
          'people': agentMatches(atlas, query).map(personSummary).toList(),
        };
      }
      return agentSearch(atlas, project, query, limit: limit, offset: offset);
    case 'person':
      return agentCard(atlas, project, input['personId']);
    case 'ancestors':
    case 'descendants':
      return agentBranch(
        atlas,
        project,
        input['personId'],
        command,
        depth: number('depth'),
        limit: limit,
        offset: offset,
      );
    case 'route':
      return agentRoute(atlas, project, input['fromId'], input['toId']);
    case 'sources':
      return agentSources(atlas, project, query, limit: limit, offset: offset);
    case 'source':
      return agentSource(
        atlas,
        project,
        input['sourceId'],
        limit: limit,
        offset: offset,
      );
    case 'findings':
      return agentFindings(atlas, project, query, limit: limit, offset: offset);
    case 'finding':
      final entry = atlas.journal
          .where((e) => e['id'] == input['entryId'])
          .firstOrNull;
      if (entry == null) {
        throw const FormatException('Zápis nenalezen / Unknown research entry');
      }
      return {
        'projectId': project,
        'revision': atlas.revision,
        'finding': entry,
      };
    default:
      throw const FormatException('Unknown command');
  }
}

Json runAgentProposal(Vault vault, Object? input, {required bool apply}) {
  if (input is! Json || input['projectId'] is! String) {
    throw const FormatException('Missing projectId');
  }
  final project = input['projectId'] as String;
  // Open a detached copy for this invocation. Nothing is written until every
  // item validates. Vault.save rechecks the revision inside its transaction.
  final atlas = vault.open(project, remember: false, readOnly: !apply);
  final change = prepareAgentChanges(atlas, project, input);
  atlas.validate();
  if (apply) vault.save(atlas);
  return {
    'status': apply ? 'saved' : 'preview',
    'revision': atlas.revision,
    ...change,
  };
}
