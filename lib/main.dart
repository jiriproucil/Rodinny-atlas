import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'agent_exchange.dart';
import 'agent_prompt.dart';
import 'assistant.dart';
import 'attachment_viewer.dart';
import 'exchange.dart';
import 'feature_guide.dart';
import 'forms.dart';
import 'model.dart';
import 'person_style.dart';
import 'person_relationships.dart';
import 'project_roots.dart';
import 'store.dart';
import 'tree.dart';
import 'tree_pdf.dart';
part 'people.dart';
part 'media.dart';
part 'all_files.dart';
part 'record_files.dart';
part 'library.dart';
part 'family_link.dart';
part 'new_person_family.dart';
part 'edit_family_fields.dart';

bool get _isMobile => Platform.isAndroid || Platform.isIOS;

Future<Directory> _projectRoot(bool en) async {
  if (!Platform.isWindows) {
    final dir = await getApplicationSupportDirectory();
    return Directory(path.join(dir.path, 'Atlas'));
  }
  final roots = windowsProjectRoots(Platform.environment['APPDATA'] ?? '');
  if (roots.length == 1) return roots.single;
  final selection = Completer<Directory>();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: atlasTheme(false),
      home: Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    en ? 'Choose a project folder' : 'Vyberte složku projektů',
                    style: const TextStyle(
                      fontFamily: 'AtlasSerif',
                      fontSize: 26,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    en
                        ? 'Several folders contain projects. Choose one for this session. No files will be moved.'
                        : 'Projekty jsou ve více složkách. Vyberte jednu pro toto spuštění. Soubory zůstanou na svém místě.',
                  ),
                  for (final dir in roots)
                    ListTile(
                      leading: const Icon(Icons.folder_open),
                      title: Text(dir.path),
                      onTap: () {
                        if (!selection.isCompleted) selection.complete(dir);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return selection.future;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'Rodinný atlas (Family Atlas)',
      ], 'Copyright © 2026 $appAuthor');
      yield LicenseEntryWithLineBreaks([
        'PT Serif',
      ], await rootBundle.loadString('assets/fonts/OFL.txt'));
      yield LicenseEntryWithLineBreaks([
        'PDFium',
      ], await rootBundle.loadString('assets/pdfium-licenses.txt'));
    });
    final en =
        WidgetsBinding.instance.platformDispatcher.locale.languageCode != 'cs';
    final vault = Vault(await _projectRoot(en));
    if (!vault.hasProjectFiles) {
      vault.setPref('locale', en ? 'en' : 'cs');
      final sample = Transfer(demonstration(en), 'demo');
      final photo = await rootBundle.load('assets/novotni-1908.png');
      final media = sample.attach(
        'Novotní-1908.png',
        photo.buffer.asUint8List(photo.offsetInBytes, photo.lengthInBytes),
      );
      for (final id in ['p4', 'p5', 'p7']) {
        sample.atlas.people[id]!.media.add(media);
      }
      sample.atlas.people['p4']!.note = en
          ? 'Fictional family. The illustration shows František, Anežka and Karel around 1908.'
          : 'Fiktivní rodina. Ilustrace zachycuje Františka, Anežku a Karla kolem roku 1908.';
      vault.create(sample);
    }
    runApp(AtlasApp(vault));
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SelectableText('Rodinný atlas · Family Atlas\n$e'),
          ),
        ),
      ),
    );
  }
}

ThemeData atlasTheme(bool dark) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff355e49),
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: dark ? const Color(0xffaccaaf) : const Color(0xff325b44),
        surface: dark ? const Color(0xff242e29) : const Color(0xfffffcf4),
        outlineVariant: dark
            ? const Color(0xff566457)
            : const Color(0xffd5cdbb),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark
        ? const Color(0xff1a241e)
        : const Color(0xfff8f5eb),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      isDense: true,
    ),
    dividerColor: scheme.outlineVariant,
    listTileTheme: const ListTileThemeData(minVerticalPadding: 10),
    appBarTheme: AppBarTheme(backgroundColor: scheme.surface),
  );
}

class _AtlasLogo extends StatelessWidget {
  const _AtlasLogo(this.size, {this.onForest = false});

  final double size;
  final bool onForest;

  @override
  Widget build(BuildContext context) => ClipRect(
    // Keep the tinted texture's outermost pixels outside the clip. They
    // can leave a hairline at fractional display scales on Android.
    child: Center(
      widthFactor: .97,
      heightFactor: .97,
      child: Image.asset(
        'assets/atlas-tree.png',
        width: size,
        height: size,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        color: onForest || Theme.of(context).brightness == Brightness.dark
            ? const Color(0xffe7d7ac)
            : const Color(0xff234332),
        excludeFromSemantics: true,
      ),
    ),
  );
}

class AtlasApp extends StatefulWidget {
  const AtlasApp(this.vault, {super.key});
  final Vault vault;
  @override
  State<AtlasApp> createState() => _AtlasAppState();
}

class _AtlasAppState extends State<AtlasApp> {
  late bool en = widget.vault.pref('locale') == 'en';
  late String theme =
      const {'system', 'light', 'dark'}.contains(widget.vault.pref('theme'))
      ? widget.vault.pref('theme')!
      : 'system';
  void config(String key, String value) {
    widget.vault.setPref(key, value);
    setState(() {
      if (key == 'locale') {
        en = value == 'en';
      } else {
        theme = value;
      }
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: en ? 'Family Atlas' : 'Rodinný atlas',
    locale: Locale(en ? 'en' : 'cs'),
    supportedLocales: const [Locale('cs'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: atlasTheme(false),
    darkTheme: atlasTheme(true),
    themeMode: ThemeMode.values.byName(theme),
    home: Home(widget.vault, en, theme, config, key: ObjectKey(widget.vault)),
  );
}

class Home extends StatefulWidget {
  const Home(this.vault, this.en, this.theme, this.configure, {super.key});
  final Vault vault;
  final bool en;
  final String theme;
  final void Function(String, String) configure;
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  static const _filesTab = 4;
  static const _projectsTab = 5;
  final fileSearchFocus = FocusNode();
  late Atlas data;
  var treeKey = GlobalKey<TreeViewState>();
  final scaffoldKey = GlobalKey<ScaffoldState>();
  final sheetMessenger = GlobalKey<ScaffoldMessengerState>();
  final externalUpdates = ValueNotifier<int>(0);
  final backingUp = ValueNotifier<bool>(false);
  final restoring = ValueNotifier<bool>(false);
  Timer? refreshTimer;
  String? refreshError;
  int tab = 0;
  String query = '';
  String catalogueQuery = '';
  _FileFilter fileFilter = _FileFilter.all;
  bool exportingTreePdf = false;
  bool settingsWarningShown = false;

  String? openingError;
  Vault get vault => widget.vault;
  // Keep the search field and results visible when the landscape keyboard
  // leaves little room for the page heading, tabs and filter chips.
  bool get compactSearch =>
      tab >= 1 &&
      tab < _projectsTab &&
      MediaQuery.viewInsetsOf(context).bottom > 0 &&
      shortDialog(context);
  String t(String cs, String en) => widget.en ? en : cs;
  List<String> get pages => [
    t('Rodokmen', 'Family tree'),
    t('Osoby', 'People'),
    t('Prameny', 'Sources'),
    t('Badatelský deník', 'Research log'),
    t('Všechny soubory', 'All files'),
    t('Projekty', 'Projects'),
    t('Nastavení', 'Settings'),
  ];
  final icons = [
    Icons.account_tree_outlined,
    Icons.people_alt_outlined,
    Icons.menu_book_outlined,
    Icons.edit_note_rounded,
    Icons.folder_open_outlined,
    Icons.folder_copy_outlined,
    Icons.settings_outlined,
  ];
  void warnAboutSettings() {
    if (vault.temporarySettings && !settingsWarningShown) {
      settingsWarningShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          message(
            t(
              'Nastavení nelze načíst. Změny nastavení platí jen do zavření aplikace. Projekty se ukládají běžně.',
              'Cannot load settings. Preferences will last for this session only. Projects are saved as usual.',
            ),
          );
        }
      });
    }
  }

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows || Platform.isMacOS || Platform.isLinux) {
      refreshTimer = Timer.periodic(
        const Duration(seconds: 2),
        (_) => checkForChanges(),
      );
    }
    try {
      var projects = vault.listProjects();
      if (projects.isEmpty && !vault.hasProjectFiles) {
        vault.create(Transfer(demonstration(widget.en), 'demo'));
        projects = vault.listProjects();
      }
      final last = vault.pref('last');
      // Remember the original choice even if its file is temporarily absent.
      // Use the spelling from the directory when reopening it on Windows.
      final preferred = projects
          .where(
            (p) =>
                p.issue == null &&
                (p.id == last ||
                    Platform.isWindows &&
                        p.id.toLowerCase() == last?.toLowerCase()),
          )
          .firstOrNull;
      final unavailable =
          last != null && validProjectId(last) && preferred == null;
      final candidates = [
        if (preferred != null) preferred.id,
        for (final p in projects)
          if (p.issue == null && p.id != preferred?.id) p.id,
      ];
      Object? failure;
      for (final id in candidates) {
        try {
          data = vault.open(id, remember: !unavailable && failure == null);
          openingError = null;
          if (unavailable || failure != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              message(
                t(
                  'Poslední projekt se nepodařilo otevřít. Je otevřený jiný projekt. Zkontrolujte seznam v Projektech.',
                  'The last project could not be opened. Another project is open. Check the list in Projects.',
                ),
              );
            });
          }
          return;
        } catch (e) {
          failure ??= e;
        }
      }
      openingError =
          '${failure ?? t("Žádný čitelný projekt.", "No readable project.")}';
      data = Atlas('');
      tab = _projectsTab;
    } catch (e) {
      openingError = '$e';
      data = Atlas('');
      tab = _projectsTab;
    }
  }

  void checkForChanges() {
    // Keep an editor's original revision until its own save or cancellation.
    final surface = sheetMessenger.currentContext ?? context;
    if (ModalRoute.isCurrentOf(surface) != true) return;
    try {
      final next = vault.reloadIfChanged(data.revision);
      refreshError = null;
      if (next == null) return;
      setState(() => data = next);
      externalUpdates.value++;
    } catch (error) {
      if (refreshError == error.toString()) return;
      refreshError = error.toString();
      message(
        '${t("Aktualizace projektu se nezdařila", "Project refresh failed")} · $error',
      );
    }
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    fileSearchFocus.dispose();
    externalUpdates.dispose();
    backingUp.dispose();
    restoring.dispose();
    super.dispose();
  }

  void message(String text) {
    final messenger =
        sheetMessenger.currentState ??
        (mounted ? ScaffoldMessenger.maybeOf(context) : null);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  String conflictMessage(Atlas source, FamilyLinkConflict e) {
    final name = source.people[e.child]?.name ?? e.child;
    final reason = switch (e.issue) {
      FamilyLinkIssue.cycle => t(
        'Tato osoba vytváří cyklus v předcích a potomcích.',
        'This relationship creates an ancestry cycle.',
      ),
      FamilyLinkIssue.overlappingParents => t(
        'Vazba k tomuto rodiči už patří do jiné rodiny. Zkontrolujte ji na kartě osoby.',
        'This link to a parent already belongs to another family. Check it on the person’s profile.',
      ),
      FamilyLinkIssue.conflictingKinds => t(
        'U rodičů jsou evidovány různé typy rodičovství. Zkontrolujte je na kartě osoby.',
        'The existing parents have different relationship types. Check them on the person’s profile.',
      ),
      FamilyLinkIssue.incompatibleRoles => t(
        'Partner nemůže být zároveň rodičem, dítětem ani sourozencem téže osoby.',
        'A partner cannot also be a parent, child or sibling of the same person.',
      ),
    };
    return '$name · $reason';
  }

  Future<void> guard(Future<void> Function() task) async {
    try {
      await task();
    } on StaleProjectEdit {
      message(
        t(
          'Projekt se mezitím změnil. Porovnejte návrh s aktualizovanou kartou.',
          'The project changed. Compare your proposal with the updated card.',
        ),
      );
    } on FamilyLinkConflict catch (e) {
      message(conflictMessage(data, e));
    } catch (e) {
      message('${t("Operace se nezdařila", "Operation failed")} · $e');
    }
  }

  Atlas draftProject() => Atlas.read(jsonDecode(jsonEncode(data.toJson())))
    ..revision = data.revision
    ..projectIdentity = data.projectIdentity;

  void commit(
    void Function(Atlas) change, [
    Map<String, Uint8List> blobs = const {},
  ]) {
    final next = draftProject();
    change(next);
    vault.save(next, blobs);
    setState(() => data = next);
  }

  void view(int n) {
    if (tab == n) return;
    setState(() {
      tab = n;
      query = '';
      catalogueQuery = '';
      fileFilter = _FileFilter.all;
    });
  }

  void redraw(VoidCallback change) => setState(change);
  void switchProject(String id) {
    final next = vault.open(id);
    treeKey = GlobalKey<TreeViewState>();
    setState(() {
      openingError = null;
      data = next;
      tab = 0;
      query = '';
      catalogueQuery = '';
      fileFilter = _FileFilter.all;
    });
  }

  Future<void> search() async {
    if (tab == _filesTab && vault.current != null) {
      fileSearchFocus.requestFocus();
      return;
    }
    if (vault.current == null || data.people.isEmpty) return;
    final entries = {for (final p in data.people.values) p.id: p.pickerLabel};
    final id = await choose(
      context,
      t,
      t('Najít osobu', 'Find a person'),
      entries,
      search: true,
    );
    if (id != null && mounted) {
      view(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        treeKey.currentState?.select(id);
      });
    }
  }

  Future<bool> linkFamily([
    String? parent,
    String? partner,
    Set<String> children = const {},
  ]) async {
    String? linkedParent;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _FamilyLinkDialog(data, t, parent, partner, children, (
        parents,
        children,
        kind,
        date,
        familyId,
      ) async {
        final applied = await commitFamily((a) {
          // A separate family was chosen even though other single-parent
          // records exist. A null target would reuse an implicit family.
          final separate =
              parents.length == 1 &&
              familyId == null &&
              a.familiesWithParents(parents).isNotEmpty;
          final target = separate
              ? Family(newId(), parents.toList())
              : a.families.where((f) => f.id == familyId).firstOrNull;
          if (separate) a.families.add(target!);
          a.connectFamily(
            parents,
            children,
            kind,
            marriageDate: date,
            targetFamily: target,
            separateParentage:
                separate ||
                parents.length == 1 &&
                    a.families.any(
                      (f) =>
                          f.parents.length == 2 &&
                          f.parents.contains(parents.first),
                    ),
          );
        });
        if (applied) linkedParent = parents.first;
        return applied;
      }),
    );
    if (saved == true && mounted) {
      message(t('Rodinné vazby uloženy.', 'Family relationships saved.'));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final tree = treeKey.currentState;
        if (tree != null && linkedParent != null) {
          tree.select(linkedParent!);
          tree.fit();
        }
      });
    }
    return saved == true;
  }

  Future<void> relatePath([String? from]) async {
    final opts = {for (final p in data.people.values) p.id: p.pickerLabel};
    final start =
        from ??
        await choose(
          context,
          t,
          t('Příbuzenská cesta · od koho?', 'Relationship path · from whom?'),
          opts,
          search: true,
        );
    if (start == null || !mounted) return;
    opts.remove(start);
    final end = await choose(
      context,
      t,
      '${data.people[start]!.name} → ${t("ke komu?", "to whom?")}',
      opts,
      search: true,
    );
    if (end == null || !mounted) return;
    await showRelationshipPath(start, end);
  }

  Future<void> showRelationshipPath(String start, String end) async {
    final steps = data.route(start, end);
    // Adoption can give a parent and child a shared parent as well.
    // Show both roles even when the shortest path uses only one of them.
    Set<String> parentsOf(String id) => {
      for (final f in data.families)
        if (f.children.containsKey(id)) ...f.parents,
    };
    final sharedParents = parentsOf(start).intersection(parentsOf(end));
    final makeLink = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('Příbuzenská cesta', 'Relationship path')),
        content: SizedBox(
          width: 430,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (sharedParents.isNotEmpty)
                Text(
                  '${t("Sourozenci", "Siblings")} · ${t("společní rodiče", "shared parents")}: ${sharedParents.map((id) => data.people[id]!.name).join(", ")}',
                ),
              if (steps.isEmpty)
                Text(
                  '${data.people[start]!.name} ↔ ${data.people[end]!.name}\n${t('Osoby zatím nejsou propojené.', 'These people are not connected yet.')}',
                ),
              for (var i = 0; i < steps.length; i++)
                ListTile(
                  leading: PersonAvatar(
                    data.people[steps[i]]!,
                    t,
                    text: '${i + 1}',
                  ),
                  title: Text(data.people[steps[i]]!.name),
                  subtitle: i == 0
                      ? null
                      : Text(linkLabel(steps[i - 1], steps[i])),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Zavřít', 'Close')),
          ),
          if (steps.isEmpty)
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.family_restroom),
              label: Text(t('Propojit tyto osoby', 'Link these people')),
            ),
        ],
      ),
    );
    if (makeLink != true || !mounted) return;
    final first = data.people[start]!.name, second = data.people[end]!.name;
    final role = await choose(context, t, '$first ↔ $second', {
      'partners': t('Jsou partneři', 'They are partners'),
      'parent':
          '${t("Rodič", "Parent")}: $first · ${t("Dítě", "Child")}: $second',
      'child':
          '${t("Rodič", "Parent")}: $second · ${t("Dítě", "Child")}: $first',
      if (data.people.length > 2)
        'siblings': t(
          'Jsou sourozenci · vybrat společného rodiče',
          'They are siblings · choose a shared parent',
        ),
    });
    if (role == null || !mounted) return;
    final saved = switch (role) {
      'partners' => await linkFamily(start, end),
      'parent' => await linkFamily(start, null, {end}),
      'child' => await linkFamily(end, null, {start}),
      _ => await linkFamily(null, null, {start, end}),
    };
    if (saved && mounted) await showRelationshipPath(start, end);
  }

  String linkLabel(String a, String b) {
    final labels = <String>{};
    for (final f in data.families) {
      if (f.parents.isEmpty &&
          f.children.containsKey(a) &&
          f.children.containsKey(b)) {
        labels.add(t('Sourozenci', 'Siblings'));
      }
      if (f.parents.contains(a) && f.parents.contains(b)) {
        labels.add(t('Partnerství', 'Partner'));
      }
      if (f.parents.contains(a) && f.children.containsKey(b)) {
        labels.add('${t("Dítě", "Child")} · ${kind(f.children[b]!)}');
      }
      if (f.children.containsKey(a) && f.parents.contains(b)) {
        labels.add('${t("Rodič", "Parent")} · ${kind(f.children[a]!)}');
      }
    }
    return labels.join('\n');
  }

  String kind(String k) =>
      ({
        'birth': t('biologický vztah', 'biological'),
        'adopted': t('osvojení', 'adoptive'),
        'foster': t('pěstounství', 'foster'),
        'other': t('jiný vztah', 'other'),
        'unknown': t('neurčeno', 'unspecified'),
      })[k] ??
      k;
  Widget sidebar(bool drawer) {
    final forest = const Color(0xff1c392b);
    final height =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).bottom -
        MediaQuery.paddingOf(context).vertical;
    final compact = height < 220 + MediaQuery.textScalerOf(context).scale(150);
    return Container(
      width: 212,
      color: forest,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!compact) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
                child: Column(
                  children: [
                    const _AtlasLogo(84, onForest: true),
                    const SizedBox(height: 4),
                    Text(
                      t('Rodinný atlas', 'Family Atlas'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: 'AtlasSerif',
                        fontSize: 25,
                        color: Color(0xfffff8e6),
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(
                color: Color(0xff496353),
                indent: 16,
                endIndent: 16,
                height: 1,
              ),
              const SizedBox(height: 16),
            ],
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  if (compact)
                    const Center(child: _AtlasLogo(48, onForest: true)),
                  for (var i = 0; i < pages.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: tab == i
                            ? const Color(0xff395b45)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        child: ListTile(
                          dense: true,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(9),
                          ),
                          leading: Icon(
                            icons[i],
                            color: const Color(0xffdbddc9),
                            size: 21,
                          ),
                          title: Text(
                            pages[i],
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: tab == i
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                          onTap: () {
                            if (drawer) Navigator.pop(context);
                            view(i);
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!compact)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    const Icon(
                      Icons.offline_pin_outlined,
                      size: 16,
                      color: Color(0xffbdcfb9),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        t('Uloženo místně', 'Saved locally'),
                        style: const TextStyle(
                          color: Color(0xffbdcfb9),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  bool get androidPhone =>
      Theme.of(context).platform == TargetPlatform.android &&
      MediaQuery.sizeOf(context).shortestSide < 600;

  @override
  Widget build(BuildContext context) {
    warnAboutSettings();
    final size = MediaQuery.sizeOf(context);
    final wide = !androidPhone && size.width >= 830;
    final phoneTree =
        androidPhone &&
        tab == 0 &&
        vault.current != null &&
        data.people.isNotEmpty;
    final body = vault.current == null && tab < _projectsTab
        ? Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SelectableText(
                    openingError == null
                        ? t(
                            'Nejdřív vytvořte nebo obnovte projekt.',
                            'Create or restore a project first.',
                          )
                        : '${t("Projekt nelze otevřít", "Unable to open project")}\n$openingError',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => view(_projectsTab),
                    icon: const Icon(Icons.folder_copy_outlined),
                    label: Text(t('Projekty', 'Projects')),
                  ),
                ],
              ),
            ),
          )
        : switch (tab) {
            0 => KeyedSubtree(
              key: ValueKey(vault.current),
              child: TreeView(
                key: treeKey,
                data: data,
                en: widget.en,
                phoneActions: phoneTree
                    ? (
                        menu: () => scaffoldKey.currentState?.openDrawer(),
                        projects: () => view(_projectsTab),
                        search: search,
                        relationship: () => guard(relatePath),
                        pdf: exportingTreePdf
                            ? null
                            : () => guard(exportTreePdf),
                      )
                    : null,
                onPerson: (id) => guard(() => profile(id)),
                onActions: (id) => guard(() async {
                  final action = await choose(
                    context,
                    t,
                    data.people[id]!.name,
                    {
                      'profile': t('Karta osoby', 'Person details'),
                      'parent': t('Přidat rodiče', 'Add parent'),
                      'partner': t('Přidat partnera', 'Add partner'),
                      'child': t('Přidat dítě', 'Add child'),
                    },
                  );
                  if (action == null || !mounted) return;
                  if (action == 'profile') {
                    await profile(id);
                  } else {
                    await relation(id, action);
                  }
                }),
                onNew: () => guard(addPerson),
                onLinkFamily: () =>
                    guard(() => linkFamily(treeKey.currentState?.focus)),
              ),
            ),
            1 => peopleList(),
            2 => sourcesPage(),
            3 => journalPage(),
            _filesTab => allFilesPage(),
            _projectsTab => projectsPage(),
            _ => settingsPage(),
          };
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): search,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): search,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: scaffoldKey,
          resizeToAvoidBottomInset: tab != 0,
          drawer: wide ? null : Drawer(width: 225, child: sidebar(true)),
          // A drawer uses local history, not a new route. Tell Android that
          // Back can dismiss it before a predictive back gesture starts.
          onDrawerChanged: androidPhone
              ? (open) =>
                    NavigationNotification(canHandlePop: open).dispatch(context)
              : null,
          body: SafeArea(
            child: Row(
              children: [
                if (wide) sidebar(false),
                Expanded(
                  child: Column(
                    children: [
                      if (!compactSearch && !phoneTree)
                        Container(
                          color: Theme.of(context).colorScheme.surface,
                          padding: EdgeInsets.symmetric(
                            horizontal: wide ? 24 : 8,
                            vertical: wide ? 14 : 7,
                          ),
                          child: Row(
                            children: [
                              if (!wide)
                                IconButton(
                                  tooltip: t('Nabídka', 'Menu'),
                                  onPressed: () =>
                                      scaffoldKey.currentState?.openDrawer(),
                                  icon: const Icon(Icons.menu),
                                ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    InkWell(
                                      onTap: () => view(_projectsTab),
                                      child: Text(
                                        data.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      pages[tab],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'AtlasSerif',
                                        fontWeight: FontWeight.w700,
                                        fontSize: wide ? 31 : 23,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (tab < 2 && vault.current != null) ...[
                                if (tab == 0 && data.people.isNotEmpty)
                                  IconButton(
                                    tooltip: t(
                                      'Uložit celý rodokmen jako PDF',
                                      'Save whole tree as PDF',
                                    ),
                                    onPressed: exportingTreePdf
                                        ? null
                                        : () => guard(exportTreePdf),
                                    icon: exportingTreePdf
                                        ? const SizedBox.square(
                                            dimension: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.picture_as_pdf_outlined,
                                          ),
                                  ),
                                IconButton(
                                  tooltip: t(
                                    'Příbuzenská cesta',
                                    'Relationship path',
                                  ),
                                  onPressed: data.people.length < 2
                                      ? null
                                      : () => guard(relatePath),
                                  icon: const Icon(Icons.route_outlined),
                                ),
                                IconButton(
                                  tooltip: t('Najít osobu', 'Find person'),
                                  onPressed: data.people.isEmpty
                                      ? null
                                      : search,
                                  icon: const Icon(Icons.search),
                                ),
                                const SizedBox(width: 6),
                                if (wide)
                                  FilledButton.icon(
                                    onPressed: () => guard(addPerson),
                                    icon: const Icon(Icons.add),
                                    label: Text(
                                      t('Přidat osobu', 'Add person'),
                                    ),
                                  )
                                else
                                  IconButton.filled(
                                    tooltip: t('Přidat osobu', 'Add person'),
                                    onPressed: () => guard(addPerson),
                                    icon: const Icon(Icons.person_add_alt),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      if (!phoneTree) const Divider(height: 1),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
