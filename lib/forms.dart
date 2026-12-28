import 'package:flutter/material.dart';

import 'model.dart' show fold;
import 'store.dart' show StaleProjectEdit;

typedef Tr = String Function(String, String);

// Changing a link or a different field must not strip indentation, line
// breaks or a leading Unicode marker from an existing transcription.
String trimEditedText(String text, String? original) =>
    text == original ? text : text.trim();

bool shortDialog(BuildContext context) =>
    MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).vertical -
        MediaQuery.paddingOf(context).vertical <
    300;

Widget dialogError(BuildContext context, String text) => Semantics(
  liveRegion: true,
  child: ConstrainedBox(
    constraints: BoxConstraints(maxHeight: shortDialog(context) ? 42 : 120),
    child: SingleChildScrollView(
      child: Text(
        text,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  ),
);

class Field {
  const Field(
    this.key,
    this.label, {
    this.initial = '',
    this.lines = 1,
    this.required = false,
    this.secret = false,
    this.choices = const {},
    this.inputBuilder,
  });
  final String key, label, initial;
  final Map<String, String> choices;
  final Widget Function(TextEditingController)? inputBuilder;
  final int lines;
  final bool required, secret;
}

Future<Map<String, String>?> editForm(
  BuildContext context,
  Tr t,
  String title,
  List<Field> fields, {
  String? action,
  String? description,
  Widget? extra,
  Widget? footer,
  String? Function(Map<String, String>)? validate,
  Future<bool> Function(BuildContext, Map<String, String>)? confirmSave,
  void Function(Map<String, String>)? save,
}) {
  return showDialog<Map<String, String>>(
    context: context,
    builder: (_) => _Entry(
      t,
      title,
      fields,
      action,
      description,
      extra,
      footer,
      validate,
      confirmSave,
      save,
    ),
  );
}

class _Entry extends StatefulWidget {
  const _Entry(
    this.t,
    this.title,
    this.fields,
    this.action,
    this.description,
    this.extra,
    this.footer,
    this.validate,
    this.confirmSave,
    this.save,
  );
  final Tr t;
  final String title;
  final List<Field> fields;
  final String? action, description;
  final Widget? extra, footer;
  final String? Function(Map<String, String>)? validate;
  final Future<bool> Function(BuildContext, Map<String, String>)? confirmSave;
  final void Function(Map<String, String>)? save;
  @override
  State<_Entry> createState() => _EntryState();
}

class _EntryState extends State<_Entry> {
  static String _initialValue(Field f) =>
      f.choices.isNotEmpty && !f.choices.containsKey(f.initial)
      ? f.choices.keys.first
      : f.initial;
  late final controls = {
    for (final f in widget.fields)
      f.key: TextEditingController(text: _initialValue(f)),
  };
  final key = GlobalKey<FormState>();
  String? error;
  bool _confirming = false;
  @override
  void dispose() {
    for (final c in controls.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final short = shortDialog(context);
    return AlertDialog(
      insetPadding: short ? const EdgeInsets.all(4) : null,
      contentPadding: short ? const EdgeInsets.all(8) : null,
      actionsPadding: short ? const EdgeInsets.symmetric(horizontal: 8) : null,
      title: short ? null : Text(widget.title),
      semanticLabel: widget.title,
      content: SizedBox(
        width: 450,
        child: SingleChildScrollView(
          child: Form(
            key: key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.description != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(widget.description!),
                  ),
                if (widget.extra != null) widget.extra!,
                for (final f in widget.fields)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child:
                        f.inputBuilder?.call(controls[f.key]!) ??
                        (f.choices.isNotEmpty
                            ? DropdownButtonFormField<String>(
                                isExpanded: true,
                                initialValue: _initialValue(f),
                                decoration: InputDecoration(labelText: f.label),
                                items: [
                                  for (final e in f.choices.entries)
                                    DropdownMenuItem(
                                      value: e.key,
                                      child: Text(
                                        e.value,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                ],
                                onChanged: (v) {
                                  if (v != null) controls[f.key]!.text = v;
                                },
                              )
                            : TextFormField(
                                controller: controls[f.key],
                                autofocus: f == widget.fields.first,
                                obscureText: f.secret,
                                maxLines: f.lines,
                                decoration: InputDecoration(labelText: f.label),
                                validator: (s) =>
                                    f.required && (s ?? '').trim().isEmpty
                                    ? widget.t(
                                        'Vyplňte toto pole',
                                        'Enter a value',
                                      )
                                    : null,
                              )),
                  ),
                if (widget.footer != null) widget.footer!,
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (error != null) dialogError(context, error!),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(widget.t('Zrušit', 'Cancel')),
        ),
        FilledButton(
          onPressed: () async {
            final route = ModalRoute.of(context);
            if (_confirming || route?.isCurrent != true) return;
            if (key.currentState!.validate()) {
              final values = {
                for (final f in widget.fields)
                  f.key: f.choices.isEmpty
                      ? trimEditedText(controls[f.key]!.text, f.initial)
                      : controls[f.key]!.text,
              };
              try {
                final issue = widget.validate?.call(values);
                if (issue != null) {
                  setState(() => error = issue);
                  return;
                }
                if (widget.confirmSave != null) {
                  _confirming = true;
                  final confirmed = await widget.confirmSave!(context, values);
                  // A dismissed dialog stays mounted during its closing animation.
                  if (!confirmed || !context.mounted || !route!.isCurrent) {
                    return;
                  }
                }
                widget.save?.call(values);
              } on StaleProjectEdit {
                if (!mounted) return;
                setState(
                  () => error = widget.t(
                    'Projekt se mezitím změnil. Zkopírujte rozepsaný text a porovnejte jej s aktuálním zápisem.',
                    'The project changed. Copy your draft and compare it with the current record.',
                  ),
                );
                return;
              } catch (e) {
                if (!mounted) return;
                setState(
                  () => error =
                      '${widget.t("Uložení se nezdařilo", "Save failed")} · $e',
                );
                return;
              } finally {
                _confirming = false;
              }
              if (context.mounted) Navigator.pop(context, values);
            }
          },
          child: Text(widget.action ?? widget.t('Uložit', 'Save')),
        ),
      ],
    );
  }
}

Future<String?> choose(
  BuildContext context,
  Tr t,
  String title,
  Map<String, String> entries, {
  bool search = false,
}) {
  String term = '';
  // The keyboard can remove both title and actions in landscape. Keep the
  // search field's editing value and focus in sync with the filtered list.
  final searchKey = search ? GlobalKey() : null;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final short = search && shortDialog(ctx);
        return AlertDialog(
          // Don't animate the full heading into the previous keyboard inset.
          key: ValueKey(short),
          insetPadding: short
              ? const EdgeInsets.all(4)
              : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
          contentPadding: short ? const EdgeInsets.all(8) : null,
          title: short ? null : Text(title),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (search)
                  TextField(
                    key: searchKey,
                    autofocus: true,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: short ? title : t('Hledat', 'Search'),
                      suffixIcon: short
                          ? IconButton(
                              tooltip: t('Zrušit', 'Cancel'),
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(ctx),
                            )
                          : null,
                    ),
                    onChanged: (s) => set(() => term = fold(s.trim())),
                  ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final e in entries.entries.where(
                        (e) => fold(e.value).contains(term),
                      ))
                        ListTile(
                          title: Text(e.value),
                          onTap: () => Navigator.pop(ctx, e.key),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: short
              ? null
              : [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(t('Zrušit', 'Cancel')),
                  ),
                ],
        );
      },
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  Tr t,
  String title,
  String body, {
  String? action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final short = shortDialog(ctx);
        return AlertDialog(
          scrollable: true,
          insetPadding: short ? const EdgeInsets.all(4) : null,
          titlePadding: short ? const EdgeInsets.all(8) : null,
          contentPadding: short
              ? const EdgeInsets.symmetric(horizontal: 8)
              : null,
          actionsPadding: short
              ? const EdgeInsets.symmetric(horizontal: 8)
              : null,
          title: Text(title),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SelectableText(body),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(t('Zrušit', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action ?? t('Potvrdit', 'Confirm')),
            ),
          ],
        );
      },
    ) ??
    false;
