part of 'main.dart';

const PortraitCrop _centeredPortrait = (x: .5, y: .5, zoom: 1);

extension _Portraits on _HomeState {
  // Created with the tree, not on camera movements. Visible relatives can
  // share a single read of a group photo without retaining the original.
  TreePortraitBuilder _treePortraitBuilder() {
    final project = vault.current;
    final atlas = data;
    late final hashes = {
      for (final m in atlas.media) m['id']: m['hash'] as String,
    };
    final pending = <String, Future<Uint8List>>{};
    var ready = Future<void>.value();
    Future<Uint8List> read(String hash) => pending.putIfAbsent(hash, () async {
      final previous = ready;
      final done = Completer<void>();
      ready = done.future;
      try {
        await previous;
        if (!mounted || vault.current != project) throw StaleProjectEdit();
        return await vault.portraitBytes(hash);
      } finally {
        pending.remove(hash);
        done.complete();
      }
    });

    return (person, diameter, initials) {
      final hash = hashes[person.portraitId];
      if (hash == null) return initials;
      return _DecodedPhoto(
        key: ValueKey((atlas.projectIdentity, person.id, hash)),
        revision: atlas.revision,
        read: () => read(hash),
        limit: 384,
        loading: initials,
        failed: initials,
        builder: (image) => _framedPhoto(
          image,
          person.portraitCrop ?? _centeredPortrait,
          diameter,
          key: ValueKey('tree-portrait-${person.id}'),
        ),
      );
    };
  }

  Widget _profilePortrait(Person person, double size, _ProfileAction act) {
    final current = person.portraitId;
    final label = current == null
        ? t('Nastavit portrét', 'Set portrait')
        : t('Změnit portrét', 'Change portrait');
    const gold = Color(0xffebd8a8);
    final border = Border.all(color: gold.withValues(alpha: .68));
    final initials = Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          person.initials,
          style: TextStyle(
            color: gold,
            fontFamily: 'AtlasSerif',
            fontSize: size * .35,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
    final file = current == null ? null : mediaById(current);
    final face = file == null
        ? initials
        : _DecodedPhoto(
            key: ValueKey((data.projectIdentity, person.id, file['hash'])),
            revision: data.revision,
            read: () => vault.bytes(file['hash']),
            limit: 900,
            failed: initials,
            builder: (image) => _framedPhoto(
              image,
              person.portraitCrop ?? _centeredPortrait,
              size - 10,
              key: const ValueKey('profile-portrait-image'),
            ),
          );
    final badge = size < 70 ? 24.0 : 30.0;
    void change() => act(() => _choosePortrait(person));
    return Semantics(
      button: true,
      label: '$label · ${person.name}',
      onTap: change,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: change,
            customBorder: const CircleBorder(),
            child: SizedBox.square(
              dimension: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: border,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: gold.withValues(alpha: .10),
                          border: border,
                        ),
                        child: face,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -2,
                    right: -2,
                    child: Container(
                      width: badge,
                      height: badge,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xfffff6db),
                        border: Border.all(
                          width: 2,
                          color: const Color(0xff234633),
                        ),
                      ),
                      child: Icon(
                        Icons.photo_camera_outlined,
                        color: const Color(0xff234633),
                        size: badge * .59,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _choosePortrait(Person person) async {
    final initial = data;
    final project = vault.current;
    bool valid() =>
        mounted && vault.current == project && identical(data, initial);
    final current = person.portraitId;
    final images = {
      for (final file in data.media)
        if (hasImagePreview(file['name'])) file['id'] as String: file,
    };
    final linked = person.media.toSet();
    final attached = [
      for (final id in linked)
        if (id != current && images.containsKey(id)) images[id]!,
    ];
    final other = {...images}..removeWhere((id, _) => linked.contains(id));
    final choice = await showDialog<({String action, Json? file})>(
      context: context,
      builder: (ctx) {
        Widget option(String value, String title, IconData icon) => ListTile(
          leading: Icon(icon, color: Theme.of(ctx).colorScheme.primary),
          title: Text(title),
          onTap: () => Navigator.pop(ctx, (action: value, file: null)),
        );
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 20,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430, maxHeight: 535),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          t('Portrét osoby', 'Profile photo'),
                          style: const TextStyle(
                            fontFamily: 'AtlasSerif',
                            fontWeight: FontWeight.bold,
                            fontSize: 21,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: t('Zrušit', 'Cancel'),
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: 10),
                    itemCount: attached.length + 1,
                    itemBuilder: (ctx, index) {
                      if (index == 0) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (current != null)
                              option(
                                'crop',
                                t('Upravit výřez', 'Adjust crop'),
                                Icons.crop,
                              ),
                            option(
                              'upload',
                              t('Nahrát fotografii', 'Upload photo'),
                              Icons.add_photo_alternate_outlined,
                            ),
                            if (_isMobile)
                              option(
                                'camera',
                                t('Vyfotit', 'Take a photo'),
                                Icons.photo_camera_outlined,
                              ),
                            if (other.isNotEmpty)
                              option(
                                'library',
                                t('Vybrat z Pramenů', 'Choose from Sources'),
                                Icons.collections_outlined,
                              ),
                            if (current != null)
                              option(
                                'clear',
                                t('Zobrazit iniciály', 'Show initials'),
                                Icons.person_outline,
                              ),
                            if (attached.isNotEmpty) ...[
                              const Divider(height: 12),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  8,
                                  18,
                                  4,
                                ),
                                child: Text(
                                  t(
                                    'Fotografie na kartě',
                                    'Photos on this profile',
                                  ),
                                  style: Theme.of(ctx).textTheme.labelLarge,
                                ),
                              ),
                            ],
                          ],
                        );
                      }
                      final file = attached[index - 1];
                      return ListTile(
                        leading: SizedBox.square(
                          dimension: 44,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(7),
                            child: _DecodedPhoto(
                              key: ValueKey(file['id']),
                              read: () => vault.bytes(file['hash']),
                              limit: 128,
                              failed: const Icon(Icons.broken_image_outlined),
                              builder: (image) =>
                                  RawImage(image: image, fit: BoxFit.cover),
                            ),
                          ),
                        ),
                        title: Text(
                          file['name'],
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: file['caption'] == null
                            ? null
                            : Text(
                                file['caption'],
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(ctx, (
                          action: 'existing',
                          file: file,
                        )),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted || !valid()) return;
    if (choice.action == 'clear') {
      commit((a) => a.people[person.id]!.portraitId = null);
      return;
    }

    late final Json file;
    Map<String, Uint8List> blobs = const {};
    var add = false;
    switch (choice.action) {
      case 'crop':
        file = mediaById(current!);
      case 'existing':
        file = choice.file!;
      case 'library':
        final selected = await choose(
          context,
          t,
          t('Fotografie v Pramenech', 'Photos in Sources'),
          {
            for (final entry in other.entries)
              entry.key: [
                entry.value['name'],
                entry.value['caption'],
              ].whereType<String>().join('\n'),
          },
          search: true,
        );
        if (selected == null || !valid()) return;
        file = other[selected]!;
      default:
        final picked = await pickAttachment(
          camera: choice.action == 'camera',
          imageOnly: true,
        );
        if (picked == null || !valid()) return;
        final item = picked.atlas.media.single;
        if (!hasImagePreview(item['name'])) {
          message(
            t(
              'Vyberte obrázek JPG, PNG, GIF, WebP nebo BMP.',
              'Choose a JPG, PNG, GIF, WebP or BMP image.',
            ),
          );
          return;
        }
        // Reuse a linked record first. A shared file can have different crops
        // on different profiles without modifying the source image.
        final matches = images.values.where((m) => m['hash'] == item['hash']);
        final existing =
            matches.where((m) => linked.contains(m['id'])).firstOrNull ??
            matches.firstOrNull;
        add = existing == null;
        file = existing ?? item;
        blobs = picked.blobs;
    }
    if (!mounted || !valid()) return;
    final initialCrop = current == file['id'] ? person.portraitCrop : null;
    final crop = await showDialog<PortraitCrop>(
      context: context,
      builder: (ctx) => _PortraitEditor(
        t: t,
        initial: initialCrop ?? _centeredPortrait,
        read: () => blobs[file['hash']] ?? vault.bytes(file['hash']),
      ),
    );
    if (crop == null || !valid()) return;
    commit((a) {
      final target = a.people[person.id]!;
      if (add) a.media.add({...file});
      if (!target.media.contains(file['id'])) target.media.add(file['id']);
      target.portraitId = file['id'];
      target.portraitCrop = crop == _centeredPortrait ? null : crop;
    }, blobs);
  }
}

// Decode just the first frame at preview size. The full original stays in the
// vault, never in the app-wide image cache.
class _DecodedPhoto extends StatefulWidget {
  const _DecodedPhoto({
    super.key,
    required this.read,
    required this.limit,
    required this.builder,
    required this.failed,
    this.loading,
    this.revision = 0,
  });
  // A save can repair missing bytes under the same hash. Panning or
  // rebuilding the tree also creates a fresh read callback, but no new data.
  final int revision;
  final FutureOr<Uint8List> Function() read;
  final Widget? loading;
  final int limit;
  final Widget Function(ui.Image image) builder;
  final Widget failed;

  @override
  State<_DecodedPhoto> createState() => _DecodedPhotoState();
}

class _DecodedPhotoState extends State<_DecodedPhoto> {
  ui.Image? image;
  bool failed = false;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_DecodedPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (failed && !_loading && widget.revision != oldWidget.revision) {
      _load();
    }
  }

  Future<void> _load() async {
    _loading = true;
    final revision = widget.revision;
    final limit = widget.limit;
    try {
      final bytes = await widget.read();
      if (!mounted) return;
      if (bytes.isEmpty) throw const FormatException('Empty image');
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      if (!mounted) {
        buffer.dispose();
        return;
      }
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (w, h) {
          if (w <= limit && h <= limit) return const ui.TargetImageSize();
          return w >= h
              ? ui.TargetImageSize(width: limit)
              : ui.TargetImageSize(height: limit);
        },
      );
      try {
        final loaded = (await codec.getNextFrame()).image;
        if (!mounted) {
          loaded.dispose();
          return;
        }
        setState(() {
          image?.dispose();
          image = loaded;
          failed = false;
        });
      } finally {
        codec.dispose();
      }
    } on StaleProjectEdit {
      if (mounted && !failed) setState(() => failed = true);
    } on Exception {
      if (mounted && !failed) setState(() => failed = true);
    } finally {
      _loading = false;
      if (mounted && failed && revision != widget.revision) {
        _load();
      }
    }
  }

  @override
  void dispose() {
    image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => failed
      ? widget.failed
      : image == null
      ? widget.loading ?? const Center(child: Icon(Icons.image_outlined))
      : widget.builder(image!);
}

Size _photoSize(ui.Image image, double diameter, double zoom) {
  final ratio = image.width / image.height;
  final short = diameter * zoom;
  return ratio >= 1 ? Size(short * ratio, short) : Size(short, short / ratio);
}

Widget _framedPhoto(
  ui.Image image,
  PortraitCrop crop,
  double diameter, {
  Key? key,
}) {
  final size = _photoSize(image, diameter, crop.zoom);
  return ClipOval(
    child: SizedBox.square(
      dimension: diameter,
      child: Stack(
        children: [
          Positioned(
            left: -(size.width - diameter) * crop.x,
            top: -(size.height - diameter) * crop.y,
            width: size.width,
            height: size.height,
            child: RawImage(
              key: key,
              image: image,
              fit: BoxFit.fill,
              filterQuality: FilterQuality.medium,
            ),
          ),
        ],
      ),
    ),
  );
}

class _PortraitEditor extends StatefulWidget {
  const _PortraitEditor({
    required this.t,
    required this.initial,
    required this.read,
  });
  final Tr t;
  final PortraitCrop initial;
  final Uint8List Function() read;

  @override
  State<_PortraitEditor> createState() => _PortraitEditorState();
}

class _PortraitEditorState extends State<_PortraitEditor> {
  late PortraitCrop crop = widget.initial;
  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final scheme = Theme.of(context).colorScheme;
    final cancel = TextButton(
      onPressed: () => Navigator.pop(context),
      child: Text(t('Zrušit', 'Cancel')),
    );
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t('Výřez portrétu', 'Crop portrait'),
                style: const TextStyle(
                  fontFamily: 'AtlasSerif',
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              _DecodedPhoto(
                read: widget.read,
                limit: 1600,
                failed: Column(
                  children: [
                    Text(
                      t(
                        'Fotografii se nepodařilo načíst. Zkontrolujte soubor nebo zvolte jiný obrázek.',
                        'Could not load this photo. Check the file or choose another image.',
                      ),
                    ),
                    cancel,
                  ],
                ),
                builder: (image) => LayoutBuilder(
                  builder: (ctx, constraints) {
                    final diameter = constraints.maxWidth.clamp(1.0, 232.0);
                    final size = _photoSize(image, diameter, crop.zoom);
                    double shift(double value, double delta, double length) =>
                        length <= diameter
                        ? .5
                        : (value - delta / (length - diameter)).clamp(0.0, 1.0);
                    double reframe(double value, double length, double zoom) {
                      final target = length * zoom / crop.zoom;
                      if (target <= diameter) return .5;
                      // Keep the same point at the centre of the circle when zooming.
                      final center =
                          (value * (length - diameter) + diameter / 2) / length;
                      return ((center * target - diameter / 2) /
                              (target - diameter))
                          .clamp(0.0, 1.0);
                    }

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MouseRegion(
                          cursor: SystemMouseCursors.move,
                          child: GestureDetector(
                            key: const ValueKey('portrait-crop'),
                            onPanUpdate: (d) => setState(
                              () => crop = (
                                x: shift(crop.x, d.delta.dx, size.width),
                                y: shift(crop.y, d.delta.dy, size.height),
                                zoom: crop.zoom,
                              ),
                            ),
                            child: _framedPhoto(image, crop, diameter),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          t(
                            'Posunutím fotografie vyberte výřez.',
                            'Drag the photo to frame the portrait.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        Row(
                          children: [
                            const Icon(Icons.zoom_out),
                            Expanded(
                              child: Slider(
                                min: 1,
                                max: 5,
                                value: crop.zoom,
                                semanticFormatterCallback: (z) =>
                                    '${(z * 100).round()} %',
                                onChanged: (z) => setState(
                                  () => crop = (
                                    x: reframe(crop.x, size.width, z),
                                    y: reframe(crop.y, size.height, z),
                                    zoom: z,
                                  ),
                                ),
                              ),
                            ),
                            const Icon(Icons.zoom_in),
                          ],
                        ),
                        const Divider(),
                        Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          children: [
                            IconButton(
                              tooltip: t('Obnovit výřez', 'Reset crop'),
                              icon: const Icon(Icons.restart_alt),
                              onPressed: () =>
                                  setState(() => crop = _centeredPortrait),
                            ),
                            cancel,
                            FilledButton(
                              onPressed: () => Navigator.pop(context, crop),
                              child: Text(t('Uložit', 'Save')),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
