part of 'main.dart';

bool _scanFileName(String name) =>
    RegExp(r'\.(pdf|jpg|jpeg|png|webp)$', caseSensitive: false).hasMatch(name);

extension _RecordScan on _HomeState {
  String get recordSizeError => t(
    'Vyberte soubor do 14 MiB. U delší matriky použijte jen potřebné strany.',
    'Select a file up to 14 MiB. For longer registers, use only the relevant pages.',
  );

  Future<void> readRecord({String? fileId}) async {
    final original = data, project = vault.current, en = widget.en;
    if (project == null) {
      message(t('Nejdřív otevřete projekt.', 'Open a project first.'));
      return;
    }
    void checkProject() {
      if (vault.current != project || !identical(data, original)) {
        throw StaleProjectEdit();
      }
    }

    final ai = await connector();
    if (ai == null || !mounted) return;
    checkProject();
    late final Json file;
    late final Uint8List bytes;
    late final Map<String, Uint8List> blobs;
    if (fileId == null) {
      final available = original.media.reversed.where(
        (m) => _scanFileName(m['name']),
      );
      final kind = await choose(context, t, scanLabel, {
        'file': t('Vybrat fotografii nebo PDF', 'Choose a photo or PDF'),
        if (available.isNotEmpty)
          'library': t('Vybrat z Pramenů', 'Choose from Sources'),
        if (_isMobile) 'camera': t('Vyfotit', 'Take a photo'),
      });
      if (kind == null || !mounted) return;
      checkProject();
      if (kind == 'library') {
        final sources = mediaSources();
        fileId = await choose(
          context,
          t,
          t('Soubory v Pramenech', 'Files in Sources'),
          {
            for (final m in available)
              m['id'] as String: [m['name'], ...?sources[m['id']]].join('\n'),
          },
          search: true,
        );
        if (fileId == null || !mounted) return;
        checkProject();
      } else {
        final tr = await pickAttachment(
          camera: kind == 'camera',
          recordOnly: true,
        );
        if (tr == null || !mounted) return;
        checkProject();
        final picked = tr.atlas.media.single;
        final same = original.media
            .where((m) => m['hash'] == picked['hash'])
            .toList();
        if (same.length > 1) {
          message(
            t(
              'Tento soubor je v projektu vícekrát. Vyberte ho přímo v Pramenech.',
              'This file is in the project more than once. Select it directly in Sources.',
            ),
          );
          return;
        }
        file = same.singleOrNull ?? picked;
        blobs = tr.blobs;
        bytes = blobs[file['hash']]!;
      }
    }
    if (fileId != null) {
      file = mediaById(fileId);
      final hash = file['hash'] as String;
      if ((vault.mediaSizes()[hash] ?? 0) > maxRecordBytes) {
        message(recordSizeError);
        return;
      }
      bytes = vault.bytes(hash);
      blobs = const {};
    }
    if (bytes.length > maxRecordBytes) {
      message(recordSizeError);
      return;
    }
    final mime = recordMimeType(bytes);
    if (mime == null) {
      message(
        t(
          'Vyberte fotografii JPG, PNG, WebP nebo dokument PDF.',
          'Choose a JPG, PNG or WebP photo or a PDF document.',
        ),
      );
      return;
    }
    final ext = switch (mime) {
      'application/pdf' => '.pdf',
      'image/jpeg' => '.jpg',
      'image/png' => '.png',
      _ => '.webp',
    };
    if (blobs.isNotEmpty && !original.media.any((m) => m['id'] == file['id'])) {
      final pickedName = file['name'] as String;
      final suffix = path.extension(pickedName).toLowerCase();
      if (!_scanFileName(pickedName)) {
        file['name'] = '$pickedName$ext';
      } else if (suffix != ext && !(suffix == '.jpeg' && ext == '.jpg')) {
        // The attachment viewer selects the reader from the saved extension.
        file['name'] = path.setExtension(pickedName, ext);
      }
    }
    final name = file['name'] as String;
    final previewFile = {...file, 'name': path.setExtension(name, ext)};
    Future<void> preview() =>
        showAttachments([previewFile], 0, pending: {file['hash']: bytes});
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          t('Odeslat doklad ke čtení?', 'Send the document for analysis?'),
        ),
        content: SizedBox(
          width: 490,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${ai.label} · ${ai.model}',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text(
                '$name · ${(bytes.length / 1048576).toStringAsFixed(2)} MiB',
              ),
              TextButton.icon(
                onPressed: preview,
                icon: const Icon(Icons.visibility_outlined),
                label: Text(t('Zobrazit doklad', 'View document')),
              ),
              const SizedBox(height: 6),
              Text(
                t(
                  'Celý soubor včetně všech stran a metadat odešlete vybranému poskytovateli. Může obsahovat osobní údaje. Služba může být zpoplatněná.',
                  'The selected provider will receive the entire file including all pages and metadata. It may contain personal data. Service charges may apply.',
                ),
              ),
              const SizedBox(height: 10),
              Text(
                t(
                  'Rodokmen zůstává v zařízení. Návrhy nejdřív zkontrolujete a sami rozhodnete, co uložit.',
                  'Your family tree stays on this device. Review the suggestions and decide what to save.',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Zrušit', 'Cancel')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.document_scanner_outlined),
            label: Text(t('Odeslat doklad', 'Send document')),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    checkProject();
    final result = await showDialog<ScanResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ReadingRecord(ai, bytes, en, t, assistantError),
    );
    if (result == null || !mounted) return;
    checkProject();
    if (result.people.isEmpty) {
      message(
        [
          t(
            'V dokladu se nepodařilo rozpoznat žádné osoby. Zkuste ostřejší výřez.',
            'No people were identified. Try a clearer crop.',
          ),
          if (result.warning.isNotEmpty) result.warning,
        ].join('\n'),
      );
      return;
    }
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _RecordReview(
          atlas: original,
          scan: result,
          file: file,
          en: en,
          t: t,
          preview: preview,
          sourceLabel: sourceLabel,
          eventLabel: eventLabel,
          save: (draft) {
            if (!mounted) throw StaleProjectEdit();
            checkProject();
            vault.save(draft.atlas, blobs);
            redraw(() => data = draft.atlas);
          },
        ),
      ),
    );
    if (saved == true && mounted) {
      message(
        t(
          'Vybrané změny a doklad jsou uložené v projektu.',
          'Selected changes and document saved to the project.',
        ),
      );
    }
  }
}

class _ReadingRecord extends StatefulWidget {
  const _ReadingRecord(this.ai, this.bytes, this.en, this.t, this.explain);
  final AtlasAssistant ai;
  final Uint8List bytes;
  final bool en;
  final Tr t;
  final String Function(Object) explain;
  @override
  State<_ReadingRecord> createState() => _ReadingRecordState();
}

class _ReadingRecordState extends State<_ReadingRecord> {
  String? error;
  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    try {
      final result = await widget.ai.analyzeRecord(widget.bytes, widget.en);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, result);
      }
    } catch (e) {
      if (mounted) setState(() => error = widget.explain(e));
    }
  }

  @override
  void dispose() {
    widget.ai.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return AlertDialog(
      scrollable: true,
      title: Text(
        error == null
            ? t('Čtu doklad', 'Reading document')
            : t('Doklad se nepodařilo přečíst', 'Could not read the document'),
      ),
      content: SizedBox(
        width: 410,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (error == null) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 16),
              Text(
                t(
                  '${widget.ai.model} hledá osoby, události a rodinné vazby.',
                  '${widget.ai.model} is looking for people, events and family relationships.',
                ),
              ),
            ] else
              Text(error!),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(
            error == null
                ? t('Přestat čekat', 'Stop waiting')
                : t('Zavřít', 'Close'),
          ),
        ),
      ],
    );
  }
}
