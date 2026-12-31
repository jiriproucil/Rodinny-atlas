part of 'tree.dart';

const _hubRadius = 108.0;
const _band = 138.0;
const _sweep = math.pi * 1.28;
const _start = -(math.pi + _sweep) / 2;

// Keep separate appearances of a shared ancestor. Only a cycle on the
// current path is invalid. The count in the toolbar is of unique people.
class FanPlan {
  static const maxRings = 10;
  // A full binary pedigree has 1,024 people in the last ring. Leave
  // room for extra recorded parents while bounding repeated paths.
  static const _minSpan = _sweep / (1 << (maxRings + 1));

  FanPlan(
    TreeAncestry ancestry,
    this.root, {
    ParentSide? side,
    required int rings,
  }) {
    final limit = rings.clamp(1, maxRings);
    final path = {root};
    people.add(root);
    void visit(
      String id,
      int depth,
      double start,
      double span,
      ParentSide? branch,
    ) {
      final parents = ancestry
          .parentsOf(id, side)
          .where((p) => !path.contains(p))
          .toList();
      if (parents.isEmpty) return;
      if (depth >= limit || span / parents.length < _minSpan) {
        more = true;
        return;
      }
      final step = span / parents.length;
      depthShown = math.max(depthShown, depth + 1);
      for (final (i, person) in parents.indexed) {
        final angle = start + step * i;
        final line = depth == 0 ? ancestry.sideOf(person) : branch;
        sectors.add(FanSector(person, depth + 1, angle, step, line));
        people.add(person);
        path.add(person);
        visit(person, depth + 1, angle, step, line);
        path.remove(person);
      }
    }

    visit(root, 0, _start, _sweep, null);
  }

  final String root;
  final sectors = <FanSector>[];
  final people = <String>{};
  int depthShown = 0;
  bool more = false;
  late final double maxScale = sectors.any((s) => s.labelHeight < 10) ? 8 : 3;
  double get _radius => _hubRadius + _band * depthShown;
  Offset get center => Offset(_radius, _radius);
  Size get size => Size(
    2 * _radius,
    _radius + math.max(_hubRadius, _radius * math.sin(_start)),
  );
  bool intersects(Rect rect) =>
      rect.overlaps(Rect.fromCircle(center: center, radius: _hubRadius)) ||
      sectors.any((s) => rect.overlaps(s.bounds.shift(center)));
}

class FanSector {
  FanSector(this.id, this.depth, this.start, this.span, this.branch);
  final String id;
  final int depth;
  final double start, span;
  final ParentSide? branch;
  double get inner => _hubRadius + _band * (depth - 1);
  double get mid => start + span / 2;
  Offset get label => Offset.fromDirection(mid, inner + _band / 2);
  late final Path path = _wedge(inner, start, span);
  late final Rect bounds = path.getBounds();
  late final double labelHeight = span == _sweep
      ? 86
      : span >= .44
      ? 74
      : math.min(
          84.0,
          1.8 * (inner * math.tan(span / 2) - _angularGap(inner, span)),
        );
}

// The gap between two narrow wedges must not consume the whole cell.
double _angularGap(double inner, double span) =>
    math.min(2.2, inner * span * .09);

Path _wedge(double inner, double start, double span) {
  final gap = _angularGap(inner, span);
  final outer = inner + _band - 2.2;
  inner += 2.2;
  return Path()
    ..arcTo(
      Rect.fromCircle(center: Offset.zero, radius: outer),
      start + gap / outer,
      span - 2 * gap / outer,
      true,
    )
    ..arcTo(
      Rect.fromCircle(center: Offset.zero, radius: inner),
      start + span - gap / inner,
      -span + 2 * gap / inner,
      false,
    )
    ..close();
}

class _WedgeClip extends CustomClipper<Path> {
  const _WedgeClip(this.sector);
  final FanSector sector;
  @override
  Path getClip(Size size) => sector.path.shift(-sector.bounds.topLeft);
  @override
  bool shouldReclip(_WedgeClip old) => sector != old.sector;
}

class _FanChart extends StatelessWidget {
  const _FanChart(
    this.plan,
    this.data,
    this.t,
    this.muted,
    this.select,
    this.details,
    this.actions,
    this.camera,
  );
  final FanPlan plan;
  final Atlas data;
  final Tr t;
  final Set<String> muted;
  final ValueChanged<String> select, details, actions;
  final TransformationController camera;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hub = Positioned.fromRect(
      rect: Rect.fromCircle(center: plan.center, radius: _hubRadius - 3),
      child: ClipOval(child: _cell(scheme, data.people[plan.root]!, null)),
    );
    final cells = <FanSector, Widget>{};

    Widget chart({Rect? viewport, double scale = 1}) {
      final overview = <FanSector>[];
      final visible = <Widget>[];
      for (final sector in plan.sectors) {
        if (viewport != null && !viewport.overlaps(sector.bounds)) continue;
        // Don't build thousands of Material widgets for labels that
        // would only be a few pixels high. Their wedges stay interactive.
        if (viewport != null && sector.labelHeight * scale < 9) {
          overview.add(sector);
          continue;
        }
        visible.add(
          cells.putIfAbsent(
            sector,
            () => Positioned.fromRect(
              key: ObjectKey(sector),
              rect: sector.bounds.shift(plan.center),
              child: ClipPath(
                clipper: _WedgeClip(sector),
                child: _cell(scheme, data.people[sector.id]!, sector),
              ),
            ),
          ),
        );
      }

      void hit(Offset location, ValueChanged<String> callback) {
        final point = location - plan.center;
        for (final sector in overview) {
          if (sector.bounds.contains(point) && sector.path.contains(point)) {
            callback(sector.id);
            return;
          }
        }
      }

      final background = CustomPaint(
        painter: _FanRings(plan, scheme, overview, muted),
      );
      return SizedBox.fromSize(
        size: plan.size,
        child: Stack(
          children: [
            Positioned.fill(
              child: overview.isEmpty
                  ? background
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (tap) => hit(tap.localPosition, select),
                      onLongPressStart: (tap) =>
                          hit(tap.localPosition, actions),
                      onSecondaryTapUp: (tap) =>
                          hit(tap.localPosition, actions),
                      child: background,
                    ),
            ),
            ...visible,
            hub,
          ],
        ),
      );
    }

    if (plan.sectors.length <= 160) return chart();
    final screen = MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: camera,
      builder: (context, _) => chart(
        viewport: Rect.fromPoints(
          camera.toScene(Offset.zero),
          camera.toScene(screen.bottomRight(Offset.zero)),
        ).shift(-plan.center).inflate(20),
        scale: camera.value.getMaxScaleOnAxis(),
      ),
    );
  }

  Widget _cell(ColorScheme scheme, Person p, FanSector? sector) {
    final root = sector == null;
    final fill = root ? scheme.primary : _sectorFill(sector, scheme);
    final ink = root ? scheme.onPrimary : scheme.onSurface;
    final hint = root
        ? t('Karta osoby', 'Person details')
        : t('Nastavit jako výchozí osobu', 'Set as starting person');
    final cell = Material(
      color: fill,
      child: Tooltip(
        message: '${p.pickerLabel}\n$hint',
        triggerMode: TooltipTriggerMode.manual,
        child: InkWell(
          onTap: () => root ? details(p.id) : select(p.id),
          onLongPress: () => actions(p.id),
          onSecondaryTap: () => actions(p.id),
          child: root
              ? Container(
                  margin: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ink.withValues(alpha: .52),
                      width: 1.6,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: _name(p, ink, 164, 128, root: true),
                )
              : _sectorLabel(sector, p, ink),
        ),
      ),
    );
    return muted.contains(p.id) ? Opacity(opacity: .45, child: cell) : cell;
  }

  Widget _sectorLabel(FanSector sector, Person person, Color ink) {
    final center = sector.label - sector.bounds.topLeft;
    // Broad sectors have horizontal names. Rotate only the narrower ones,
    // keeping the text upright on the left as well as the right.
    final fullBand = sector.span == _sweep;
    final wide = sector.span >= .44;
    final height = sector.labelHeight;
    final width = fullBand
        ? (sector.depth == 1 ? 180.0 : 232.0)
        : wide
        ? 108.0
        : _band - 24;
    final angle = wide ? 0.0 : math.atan(math.tan(sector.mid));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fromRect(
          rect: Rect.fromCenter(center: center, width: width, height: height),
          child: Transform.rotate(
            angle: angle,
            child: _name(person, ink, width, height, fullBand: fullBand),
          ),
        ),
      ],
    );
  }

  Widget _name(
    Person person,
    Color ink,
    double width,
    double height, {
    bool root = false,
    bool fullBand = false,
  }) {
    final years = person.years;
    final tight = height < 42;
    final (nameSize, yearSize) = switch ((root, fullBand)) {
      (true, _) => (26.0, 19.0),
      (_, true) => (23.0, 18.0),
      _ => (20.0, 16.0),
    };
    return SizedBox(
      width: width,
      height: height,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                person.name,
                textAlign: TextAlign.center,
                maxLines: tight ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: ink,
                  fontFamily: 'AtlasSerif',
                  fontSize: tight ? math.min(nameSize, height / 1.1) : nameSize,
                  height: 1.1,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (!tight && years != '… – …') ...[
                const SizedBox(height: 5),
                Text(
                  years,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink.withValues(alpha: .86),
                    fontSize: yearSize,
                  ),
                ),
              ],
              if (root) ...[
                const SizedBox(height: 8),
                Icon(Icons.info_outline, color: ink, size: 22),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Color _sectorFill(FanSector sector, ColorScheme scheme) {
  final accent = switch (sector.branch) {
    ParentSide.paternal => personAccent('M', scheme),
    ParentSide.maternal => personAccent('F', scheme),
    null => scheme.primary,
  };
  return Color.alphaBlend(
    accent.withValues(alpha: math.max(.16, .39 - .036 * sector.depth)),
    scheme.surface,
  );
}

class _FanRings extends CustomPainter {
  _FanRings(this.plan, this.scheme, this.overview, this.muted);
  final List<FanSector> overview;
  final Set<String> muted;
  final FanPlan plan;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(plan.center.dx, plan.center.dy);
    final paint = Paint()..color = scheme.outlineVariant.withValues(alpha: .34);
    for (var depth = 1; depth <= plan.depthShown; depth++) {
      canvas.drawPath(
        _wedge(_hubRadius + (depth - 1) * _band, _start, _sweep),
        paint,
      );
    }
    for (final sector in overview) {
      final color = _sectorFill(sector, scheme);
      paint.color = muted.contains(sector.id)
          ? color.withValues(alpha: .45)
          : color;
      canvas.drawPath(sector.path, paint);
    }
  }

  @override
  bool shouldRepaint(_FanRings old) =>
      old.plan != plan ||
      old.scheme != scheme ||
      old.overview != overview ||
      old.muted != muted;
}
