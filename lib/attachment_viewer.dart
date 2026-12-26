import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:pdfrx/pdfrx.dart'
    show PdfViewer, PdfViewerController, PdfViewerParams;
import 'package:url_launcher/url_launcher.dart';

import 'attachment_text.dart';
import 'forms.dart' show Tr;
import 'model.dart' show Json;

final _imageName = RegExp(
  r'\.(jpg|jpeg|png|gif|webp|bmp)$',
  caseSensitive: false,
);

bool hasImagePreview(String name) => _imageName.hasMatch(name);
bool hasPdfPreview(String name) => name.toLowerCase().endsWith('.pdf');
bool hasPlainTextPreview(String name) => name.toLowerCase().endsWith('.txt');
bool hasMarkdownPreview(String name) {
  final lower = name.toLowerCase();
  return lower.endsWith('.md') || lower.endsWith('.markdown');
}

bool hasTextPreview(String name) =>
    hasPlainTextPreview(name) || hasMarkdownPreview(name);
bool hasAttachmentPreview(String name) =>
    hasImagePreview(name) || hasPdfPreview(name) || hasTextPreview(name);
bool opensInDocumentReader(String name) =>
    hasPdfPreview(name) || hasPlainTextPreview(name);

class AttachmentViewer extends StatefulWidget {
  const AttachmentViewer({
    super.key,
    required this.files,
    required this.initialIndex,
    required this.readBytes,
    required this.openDocument,
    this.onDelete,
    required this.t,
  });

  final List<Json> files;
  final int initialIndex;
  final Uint8List Function(Json file) readBytes;
  final Future<void> Function(Json file) openDocument;
  final Future<bool> Function(Json file)? onDelete;
  final Tr t;

  @override
  State<AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends State<AttachmentViewer> {
  static const _maxScale = 8.0;
  final _transform = TransformationController();
  final _viewport = GlobalKey();
  late final _files = widget.files.toList();
  late int _index;
  bool _deleting = false;
  Uint8List? _bytes;
  String? _text;
  double _textZoom = 1;
  PdfViewerController? _pdf;
  bool _pdfReady = false;

  Json get file => _files[_index];
  String get name => file['name'] as String;

  @override
  void initState() {
    super.initState();
    _select(widget.initialIndex);
  }

  void _select(int index) {
    _index = index;
    _transform.value = Matrix4.identity();
    _bytes = null;
    _text = null;
    _textZoom = 1;
    _pdf = hasPdfPreview(name) ? PdfViewerController() : null;
    _pdfReady = false;
    if (hasAttachmentPreview(name)) {
      try {
        _bytes = widget.readBytes(file);
        if (hasPlainTextPreview(name)) {
          _text = decodePlainText(_bytes!);
        } else if (hasMarkdownPreview(name)) {
          _text = utf8.decode(_bytes!);
        }
      } on Exception {
        // Keep the remaining files browsable even if this attachment is damaged.
      }
    }
  }

  void _step(int delta) {
    if (_deleting) return;
    final next = _index + delta;
    if (next >= 0 && next < _files.length) setState(() => _select(next));
  }

  Future<void> _delete() async {
    if (_deleting || ModalRoute.isCurrentOf(context) != true) return;
    _deleting = true;
    try {
      if (!await widget.onDelete!(file) || !mounted) return;
      if (_files.length == 1) {
        Navigator.pop(context);
        return;
      }
      setState(() {
        _files.removeAt(_index);
        _select(_index.clamp(0, _files.length - 1));
      });
    } finally {
      _deleting = false;
    }
  }

  void _zoom(double factor) {
    final size = _viewport.currentContext?.size;
    if (size == null || size.isEmpty) return;
    final scale = (_transform.value.getMaxScaleOnAxis() * factor).clamp(
      1.0,
      _maxScale,
    );
    final center = size.center(Offset.zero);
    final point = _transform.toScene(center);
    // Keep the same point under the middle of the viewport, including after a pan.
    final x = (center.dx - point.dx * scale).clamp(
      size.width * (1 - scale),
      0.0,
    );
    final y = (center.dy - point.dy * scale).clamp(
      size.height * (1 - scale),
      0.0,
    );
    _transform.value = Matrix4.identity()
      ..translateByDouble(x, y, 0, 1)
      ..scaleByDouble(scale, scale, scale, 1);
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  Widget _documentAction() {
    final reader = opensInDocumentReader(name);
    return FilledButton.tonalIcon(
      icon: Icon(reader ? Icons.open_in_new : Icons.save_alt),
      label: Text(
        reader
            ? widget.t('Otevřít v aplikaci', 'Open in app')
            : widget.t('Uložit jako…', 'Save as…'),
      ),
      onPressed: () => widget.openDocument(file),
    );
  }

  Future<void> _followLink(String label, String? href, String title) async {
    if (href == null || href.isEmpty) return;
    final link = Uri.tryParse(href);
    if (link != null &&
        (link.scheme == 'https' || link.scheme == 'http') &&
        link.host.isNotEmpty) {
      try {
        if (await launchUrl(link, mode: LaunchMode.externalApplication)) return;
      } on Exception {
        // The address is still available to copy if a browser cannot open it.
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(label.isEmpty ? widget.t('Odkaz', 'Link') : label),
        content: SelectableText(href),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(widget.t('Zavřít', 'Close')),
          ),
        ],
      ),
    );
  }

  Widget _textPreview() {
    final t = widget.t, source = _text;
    final plain = hasPlainTextPreview(name);
    if (source == null) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                plain
                    ? t(
                        'Text se nepodařilo přečíst.',
                        'Unable to decode this text.',
                      )
                    : t(
                        'Text se nepodařilo přečíst v kódování UTF-8.',
                        'Unable to read this text as UTF-8.',
                      ),
              ),
              const SizedBox(height: 8),
              _documentAction(),
            ],
          ),
        ),
      );
    }
    if (source.trim().isEmpty) {
      return Center(child: Text(t('Prázdný dokument', 'Empty document')));
    }
    final theme = Theme.of(context);
    final documentTheme = theme.copyWith(
      textTheme: theme.textTheme.apply(fontSizeFactor: _textZoom),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: SelectionArea(
          key: ObjectKey(file),
          child: plain
              ? SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: SizedBox(
                    width: double.infinity,
                    child: Text(
                      source,
                      style: documentTheme.textTheme.bodyLarge,
                    ),
                  ),
                )
              : Markdown(
                  data: source,
                  padding: const EdgeInsets.all(18),
                  styleSheet: MarkdownStyleSheet.fromTheme(documentTheme)
                      .copyWith(tableColumnWidth: const IntrinsicColumnWidth()),
                  onTapLink: _followLink,
                  imageBuilder: (_, title, alt) => Text(
                    (alt?.isNotEmpty ?? false)
                        ? alt!
                        : title ?? t('Obrázek', 'Image'),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _preview() {
    final t = widget.t;
    final bytes = _bytes;
    final pdf = _pdf;
    if (hasTextPreview(name) && bytes != null) return _textPreview();
    if (pdf != null && bytes != null) {
      return PdfViewer.data(
        bytes,
        key: ObjectKey(file),
        sourceName: file['hash'],
        controller: pdf,
        params: PdfViewerParams(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
          onKey: (_, key, _) =>
              key == LogicalKeyboardKey.arrowLeft ||
                  key == LogicalKeyboardKey.arrowRight
              ? false
              : null,
          onViewerReady: (_, controller) {
            if (mounted && identical(controller, _pdf)) {
              setState(() => _pdfReady = true);
            }
          },
          loadingBannerBuilder: (_, _, _) =>
              const Center(child: CircularProgressIndicator()),
          errorBannerBuilder: (_, _, _, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('PDF nelze zobrazit', 'Unable to display PDF')),
                const SizedBox(height: 8),
                _documentAction(),
              ],
            ),
          ),
        ),
      );
    }
    if (hasImagePreview(name) && bytes != null) {
      return InteractiveViewer(
        key: ObjectKey(file),
        transformationController: _transform,
        minScale: 1,
        maxScale: _maxScale,
        child: Image.memory(
          bytes,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Center(
            child: Text(t('Obrázek nelze zobrazit', 'Unable to display image')),
          ),
        ),
      );
    }
    if (hasAttachmentPreview(name)) {
      return Center(
        child: Text(t('Soubor nelze načíst', 'Unable to read file')),
      );
    }
    return Center(child: _documentAction());
  }

  Widget _zoomControls(
    double scale,
    VoidCallback? smaller,
    VoidCallback? larger,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(
        tooltip: widget.t('Oddálit', 'Zoom out'),
        icon: const Icon(Icons.zoom_out),
        onPressed: smaller,
      ),
      Text('${(scale * 100).round()} %'),
      IconButton(
        tooltip: widget.t('Přiblížit', 'Zoom in'),
        icon: const Icon(Icons.zoom_in),
        onPressed: larger,
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final pdf = _pdf;
    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      constraints: const BoxConstraints(maxWidth: 1120, maxHeight: 860),
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _step(-1),
          const SingleActivator(LogicalKeyboardKey.arrowRight): () => _step(1),
        },
        child: Focus(
          autofocus: true,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: name,
                        child: Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                    if ((pdf != null && _pdfReady) ||
                        (hasPlainTextPreview(name) && _text != null))
                      IconButton(
                        tooltip: t('Otevřít v aplikaci', 'Open in app'),
                        onPressed: () => widget.openDocument(file),
                        icon: const Icon(Icons.open_in_new),
                      ),
                    if (hasMarkdownPreview(name) && _text != null)
                      IconButton(
                        tooltip: t('Uložit kopii', 'Save a copy'),
                        onPressed: () => widget.openDocument(file),
                        icon: const Icon(Icons.download_outlined),
                      ),
                    if (widget.onDelete != null)
                      IconButton(
                        tooltip: t('Smazat přílohu', 'Delete attachment'),
                        color: Theme.of(context).colorScheme.error,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _delete,
                      ),
                    IconButton(
                      tooltip: t('Zavřít', 'Close'),
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ColoredBox(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: SizedBox.expand(key: _viewport, child: _preview()),
                ),
              ),
              if (_files.length > 1 || _bytes != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    children: [
                      if (_files.length > 1)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: t(
                                'Předchozí příloha',
                                'Previous attachment',
                              ),
                              icon: const Icon(Icons.chevron_left),
                              onPressed: _index > 0 ? () => _step(-1) : null,
                            ),
                            Semantics(
                              liveRegion: true,
                              child: Text('${_index + 1} / ${_files.length}'),
                            ),
                            IconButton(
                              tooltip: t('Další příloha', 'Next attachment'),
                              icon: const Icon(Icons.chevron_right),
                              onPressed: _index + 1 < _files.length
                                  ? () => _step(1)
                                  : null,
                            ),
                          ],
                        ),
                      if (pdf != null && _pdfReady)
                        AnimatedBuilder(
                          animation: pdf,
                          builder: (context, _) {
                            if (!pdf.isReady) return const SizedBox.shrink();
                            return Wrap(
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 16,
                              children: [
                                if (pdf.pageCount > 1)
                                  Text(
                                    '${t("Strana", "Page")} ${pdf.pageNumber ?? 1} / ${pdf.pageCount}',
                                  ),
                                _zoomControls(
                                  pdf.currentZoom,
                                  pdf.currentZoom > pdf.minScale + 0.001
                                      ? pdf.zoomDown
                                      : null,
                                  pdf.currentZoom < pdf.maxScale - 0.001
                                      ? pdf.zoomUp
                                      : null,
                                ),
                              ],
                            );
                          },
                        ),
                      if (_text?.trim().isNotEmpty ?? false)
                        _zoomControls(
                          _textZoom,
                          _textZoom > .75
                              ? () => setState(() => _textZoom -= .25)
                              : null,
                          _textZoom < 3
                              ? () => setState(() => _textZoom += .25)
                              : null,
                        ),
                      if (hasImagePreview(name) && _bytes != null)
                        ValueListenableBuilder<Matrix4>(
                          valueListenable: _transform,
                          builder: (context, matrix, _) {
                            final scale = matrix.getMaxScaleOnAxis();
                            return _zoomControls(
                              scale,
                              scale > 1.001 ? () => _zoom(1 / 1.5) : null,
                              scale < _maxScale - 0.001
                                  ? () => _zoom(1.5)
                                  : null,
                            );
                          },
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
