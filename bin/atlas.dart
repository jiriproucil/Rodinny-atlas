import 'dart:convert';
import 'dart:io';

import 'package:family_atlas/agent_commands.dart';
import 'package:family_atlas/agent_exchange.dart';
import 'package:family_atlas/model.dart';
import 'package:family_atlas/project_roots.dart';
import 'package:family_atlas/store.dart';

const usage = '''
Family Atlas | Local assistant commands
Author: $appAuthor

atlas describe                        JSON command reference, no data access
atlas [--root DIRECTORY] COMMAND

Read only:
  projects
  overview PROJECT_ID
  search PROJECT_ID [NAME_OR_YEAR] [--limit N] [--offset N]
  person PROJECT_ID PERSON_ID
  ancestors PROJECT_ID PERSON_ID [--depth N] [--limit N] [--offset N]
  descendants PROJECT_ID PERSON_ID [--depth N] [--limit N] [--offset N]
  route PROJECT_ID FROM_ID TO_ID
  sources PROJECT_ID [TEXT] [--limit N] [--offset N]
  source PROJECT_ID SOURCE_ID [--limit N] [--offset N]
  findings PROJECT_ID [TEXT] [--limit N] [--offset N]
  finding PROJECT_ID ENTRY_ID
  query REQUEST.json                  one read command as compact JSON
  preview PROPOSAL.json               validate one change or a batch

Write:
  apply PROPOSAL.json                 save all changes in one transaction

Use - instead of a file for UTF-8 JSON on stdin. Example for query -:
{"command":"search","projectId":"PROJECT_ID","query":"Novotny","limit":5}
Use nextOffset for more results. Named search without flags returns all
matches for compatibility. Depth 1..10 (default 3), limit 1..100 (default 20).
Use person.proposalTemplate and retain the current revision. Preview first.
For conflicting evidence replace event and citation with finding {title, note}.
After saving read person or finding again. See atlas describe for details.
''';

Directory defaultRoot() {
  final roaming = Platform.environment['APPDATA'];
  if (Platform.isWindows && roaming != null) {
    final roots = windowsProjectRoots(roaming);
    if (roots.length == 1) return roots.single;
    throw FormatException(
      'Více složek projektů. Vyberte pomocí --root / Multiple project folders. '
      'Specify --root: ${roots.map((d) => d.path).join(' | ')}',
    );
  }
  throw const FormatException('Specify the Atlas data directory with --root');
}

Future<Object?> _readJson(String file) async {
  final text = file == '-'
      ? await stdin.transform(utf8.decoder).join()
      : await File(file).readAsString();
  return jsonDecode(text);
}

Future<void> main(List<String> arguments) async {
  stdout.encoding = utf8;
  stderr.encoding = utf8;
  Vault? opened;
  try {
    final args = [...arguments];
    Directory? root;
    if (args.firstOrNull == '--root') {
      if (args.length < 3 || args[1].trim().isEmpty) {
        throw const FormatException('Expected --root DIRECTORY COMMAND');
      }
      root = Directory(args[1]);
      args.removeRange(0, 2);
    }
    if (args.isEmpty || args.first == 'help' || args.first == '--help') {
      stdout.write(usage);
      return;
    }
    Vault open({bool settings = false}) =>
        opened = Vault.existing(root ?? defaultRoot(), readSettings: settings);
    final Json result;
    switch (args) {
      case ['describe']:
        result = agentDescription();
      case [final command, final file]
          when command == 'preview' || command == 'apply':
        final input = await _readJson(file);
        result = runAgentProposal(open(), input, apply: command == 'apply');
      default:
        final query = switch (args) {
          ['query', final file] => await _readJson(file),
          _ => positionalQuery(args),
        };
        result = runAgentQuery(
          open(settings: query is Json && query['command'] == 'projects'),
          query,
          positional: args.first != 'query',
        );
    }
    stdout.writeln(
      args.first == 'query'
          ? jsonEncode(result)
          : const JsonEncoder.withIndent('  ').convert(result),
    );
  } catch (error) {
    stderr.writeln(
      jsonEncode({
        'error': error.toString(),
        'code': switch (error) {
          StaleProjectEdit() || StaleProposal() => 'stale_revision',
          InvalidAgentChange() => 'invalid_change',
          FormatException() => 'invalid_input',
          FileSystemException() => 'file_error',
          _ => 'project_error',
        },
        if (error is InvalidAgentChange) 'changeIndex': error.index,
      }),
    );
    exitCode = 1;
  } finally {
    opened?.close();
  }
}
