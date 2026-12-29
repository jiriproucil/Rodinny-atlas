import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'forms.dart' show Tr;
import 'model.dart';
import 'person_style.dart';
part 'tree_surname_filter.dart';
part 'tree_phone.dart';
part 'tree_layout.dart';
part 'tree_timeline.dart';

const cardWidth = 200.0, cardHeight = 72.0, xStep = 272.0, yStep = 192.0;
const treeLinkColors = [
  Color(0xff386a58),
  Color(0xff93542f),
  Color(0xff456984),
  Color(0xff7c5481),
];

class _TreeFamilies {
  _TreeFamilies(Atlas data) {
    for (final family in data.families) {
      for (final p in family.parents) {
        (asParent[p] ??= []).add(family);
      }
      for (final c in family.children.keys) {
        (asChild[c] ??= []).add(family);
      }
    }
  }
  final asParent = <String, List<Family>>{}, asChild = <String, List<Family>>{};

  Set<String> immediate(String id) {
    final households = <Family>{...?asParent[id], ...?asChild[id]};
    for (final family in asChild[id] ?? const <Family>[]) {
      for (final p in family.parents) {
        households.addAll(asParent[p] ?? const []);
      }
    }
    return {
      id,
      for (final f in households) ...f.parents,
      for (final f in households) ...f.children.keys,
      for (final f in asParent[id] ?? const <Family>[])
        for (final c in f.children.keys)
          for (final other in asChild[c] ?? const <Family>[]) ...other.parents,
    };
  }

  // Follow each direction separately. A descendant's partner belongs with
  // their family, but their independent line is opened from their own card.
  Iterable<String> branch(String id) sync* {
    yield* immediate(id);
    for (final up in [true, false]) {
      final todo = [id], seen = {id};
      final visitedFamilies = <Family>{};
      while (todo.isNotEmpty) {
        final person = todo.removeLast();
        for (final f in (up ? asChild : asParent)[person] ?? const <Family>[]) {
          if (!visitedFamilies.add(f)) continue;
          if (!up) yield* f.parents;
          for (final next in up ? f.parents : f.children.keys) {
            if (seen.add(next)) {
              yield next;
              if (!up) {
                for (final parentFamily in asChild[next] ?? const <Family>[]) {
                  yield* parentFamily.parents;
                }
              }
              todo.add(next);
            }
          }
        }
      }
    }
  }
}

class _LineArt extends CustomPainter {
  _LineArt(this.plan, this.dark, double scale, this.focus, this.hover)
    : showDots = scale > .35,
      weight = (1 / scale).clamp(1.0, 2.1),
      super(repaint: hover);
  final TreePlan plan;
  final bool dark, showDots;
  final double weight;
  final String? focus;
  final ValueNotifier<String?> hover;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = canvas.getLocalClipBounds().intersect(Offset.zero & size);
    if (showDots && bounds.width * bounds.height < 2500000) {
      final dot = Paint()
        ..color = dark ? const Color(0xff374239) : const Color(0xffdedbd0);
      for (
        double x = (bounds.left / 18).floor() * 18;
        x < bounds.right;
        x += 18
      ) {
        for (
          double y = (bounds.top / 18).floor() * 18;
          y < bounds.bottom;
          y += 18
        ) {
          canvas.drawCircle(Offset(x, y), .8, dot);
        }
      }
    }
    const darkInks = [
      Color(0xff96c5a7),
      Color(0xffe1ad83),
      Color(0xff9ec2df),
      Color(0xffd1aad0),
    ];
    final palette = dark ? darkInks : treeLinkColors;
    final outline = Paint()
      ..color = dark ? const Color(0xff1a241e) : const Color(0xfff8f5eb)
      ..style = PaintingStyle.stroke;
    final pen = Paint()..style = PaintingStyle.stroke;
    final dot = Paint();
    // Draw the traced family last so it passes over unrelated crossings.
    // Keep the gap at crossings visible when zooming out, but cap the
    // compensation so separate tracks never merge in the overview.
    final trace = focus ?? hover.value;
    final halo = math.min(weight, 1.5);
    final clip = bounds.inflate(7);
    for (final selected in trace == null ? [false] : [false, true]) {
      for (final link in plan.familyLines) {
        if (!clip.overlaps(link.bounds)) continue;
        final direct =
            trace != null &&
            (link.family.parents.contains(trace) ||
                link.family.children.containsKey(trace));
        if (direct != selected) continue;
        pen.color = palette[link.colorIndex].withValues(
          alpha: trace == null || direct ? 1 : .48,
        );
        pen.strokeWidth = (direct ? 2.8 : 1.8) * weight;
        outline.strokeWidth = pen.strokeWidth + 5 * halo;
        canvas.drawPath(link.path, outline);
        canvas.drawPath(link.path, pen);
        dot.color = pen.color;
        for (final joint in link.joints) {
          canvas.drawCircle(joint, (direct ? 3.6 : 3.0) * halo, dot);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_LineArt old) =>
      old.plan != plan ||
      old.dark != dark ||
      old.showDots != showDots ||
      old.weight != weight ||
      old.hover != hover ||
      old.focus != focus;
}

class TreeView extends StatefulWidget {
  const TreeView({
    super.key,
    required this.data,
    required this.en,
    required this.onPerson,
    required this.onActions,
    required this.onNew,
    required this.onLinkFamily,
    this.phoneActions,
  });
  final Atlas data;
  final bool en;
  final ValueChanged<String> onPerson, onActions;
  final VoidCallback onNew, onLinkFamily;
  final PhoneTreeActions? phoneActions;
  @override
  State<TreeView> createState() => TreeViewState();
}

class TreeViewState extends State<TreeView>
    with SingleTickerProviderStateMixin {
  final camera = TransformationController(), expanded = <String>{};
  final _hovered = ValueNotifier<String?>(null);
  void _clearHover() => _hovered.value = null;
  String? _overviewPerson(Offset point) {
    for (final entry in plan.points.entries) {
      if ((entry.value & const Size(cardWidth, cardHeight)).contains(point)) {
        return entry.key;
      }
    }
    return null;
  }

  late final AnimationController pan =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 180),
      )..addListener(
        () => camera.value = panTween.transform(
          Curves.easeOut.transform(pan.value),
        ),
      );
  late Matrix4Tween panTween;
  final history =
      <
        ({
          String? id,
          _SurnameFilter? surname,
          Set<String> expanded,
          Matrix4 matrix,
          Size frame,
          Size? fittedSize,
          MapEntry<String, Offset>? anchor,
        })
      >[];
  String? focus;
  _SurnameFilter? _surname;
  bool _dimDeceased = false;
  Set<String> _muted = const {};
  late TreePlan plan;
  late _TreeFamilies _families;
  final _expandable = <String, bool>{};
  Size frame = Size.zero;
  Matrix4? _restoring;
  String t(String cs, String en) => widget.en ? en : cs;
  @override
  void initState() {
    super.initState();
    camera.addListener(_clearHover);
    _families = _TreeFamilies(widget.data);
    layout();
  }

  @override
  void didUpdateWidget(TreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      pan.stop();
      _families = _TreeFamilies(widget.data);
      _updateMuted();
      final people = widget.data.people;
      final previous = plan;
      final sameOverview =
          focus == null &&
          !frame.isEmpty &&
          oldWidget.data.projectIdentity == widget.data.projectIdentity &&
          previous.points.isNotEmpty;
      expanded.removeWhere((id) => !people.containsKey(id));
      history.removeWhere(
        (s) =>
            s.id != null && !people.containsKey(s.id) ||
            s.expanded.any((id) => !people.containsKey(id)),
      );
      if (!widget.data.people.containsKey(focus)) focus = null;
      final previousSurname = _surname;
      final previousPoint = plan.points[focus];
      layout();
      // An active surname filter can gain or lose cards after an edit.
      // Keep the fitted result or the card being read, as in the full tree.
      if (sameOverview && previousSurname == _surname) {
        _restoreOverview(previous);
      }
      if (previousSurname != null && _surname == null) {
        openOverview();
      } else if (!frame.isEmpty && !_hasVisibleCard()) {
        _frameCurrentView();
      } else if (focus != null && !frame.isEmpty) {
        final current = plan.points[focus];
        bool onScreen(Offset p) => (Offset.zero & frame).overlaps(
          MatrixUtils.transformRect(
            camera.value,
            p & const Size(cardWidth, cardHeight),
          ),
        );
        if (previousPoint != null &&
            current != null &&
            previousPoint != current &&
            onScreen(previousPoint) &&
            !onScreen(current)) {
          _frameSelection(focus!);
        }
      }
    }
  }

  @override
  void dispose() {
    pan.dispose();
    camera.dispose();
    _hovered.dispose();
    super.dispose();
  }

  void layout() {
    _clearHover();
    _expandable.clear();
    Set<String>? shown;
    if (focus != null) {
      final visible = _families.immediate(focus!);
      final reached = <String>{};
      if (expanded.contains(focus)) {
        final immediateCount = visible.length;
        visible.addAll(_families.branch(focus!));
        if (visible.length > immediateCount) reached.add(focus!);
      }
      final todo = visible
          .where((id) => id != focus && expanded.contains(id))
          .toList();
      reached.addAll(todo);
      while (todo.isNotEmpty) {
        for (final id in _families.branch(todo.removeLast())) {
          if (visible.add(id) && expanded.contains(id) && reached.add(id)) {
            todo.add(id);
          }
        }
      }
      expanded.retainAll(reached);
      shown = visible;
    }
    if (_surname != null) {
      final members = _surname!.members(widget.data);
      if (members.isEmpty) {
        _surname = null;
      } else {
        shown = members;
      }
    }
    plan = TreePlan(widget.data, shown);
  }

  void _updateMuted() {
    _muted = _dimDeceased
        ? {
            for (final p in widget.data.people.values)
              if (p.isDeceased) p.id,
          }
        : const {};
  }

  void _setDimDeceased(bool value) => setState(() {
    _dimDeceased = value;
    _updateMuted();
  });

  String? get _selection => focus != null
      ? widget.data.people[focus]!.name
      : _surname?.names.join(', ');
  String get _counts => '${plan.points.length} / ${widget.data.people.length}';

  Future<void> _filterSurname() async {
    final chosen = await showDialog<_SurnameFilter>(
      context: context,
      builder: (_) => _SurnameSearch(widget.data, t, _surname),
    );
    if (!mounted || chosen == null) return;
    remember();
    setState(() {
      _surname = chosen;
      focus = null;
      expanded.clear();
      layout();
    });
    fit();
  }

  bool canExpand(String id) =>
      focus == null ||
      expanded.contains(id) ||
      _expandable.putIfAbsent(
        id,
        () =>
            plan.points.length < widget.data.people.length &&
            _families.branch(id).any((p) => !plan.points.containsKey(p)),
      );

  void remember() {
    _restoring = null;
    final visible = _visibleScene;
    final fitted = _fits(visible, plan.size);
    history.add((
      id: focus,
      surname: _surname,
      expanded: {...expanded},
      matrix: camera.value.clone(),
      frame: frame,
      fittedSize: fitted ? plan.size : null,
      anchor: fitted ? null : _nearestCard(plan, visible),
    ));
  }

  void move(double scale, Offset center, {bool animate = false}) {
    pan.stop();
    final target = Matrix4.identity()
      ..translateByDouble(
        frame.width / 2 - center.dx * scale,
        frame.height / 2 - center.dy * scale,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, scale, 1);
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      panTween = Matrix4Tween(begin: camera.value.clone(), end: target);
      pan.forward(from: 0);
    } else {
      camera.value = target;
    }
  }

  void fit() {
    if (frame.isEmpty) return;
    final scale = math
        .min(
          (frame.width - 24) / plan.size.width,
          (frame.height - 38) / plan.size.height,
        )
        .clamp(0.0000001, 1.25);
    move(scale, plan.size.center(Offset.zero));
  }

  Rect get _visibleScene => Rect.fromPoints(
    camera.toScene(Offset.zero),
    camera.toScene(frame.bottomRight(Offset.zero)),
  );

  bool _fits(Rect visible, Size size) =>
      visible.contains(Offset.zero) &&
      visible.contains(size.bottomRight(Offset.zero));

  void _restoreOverview(TreePlan previous) {
    final visible = _visibleScene;
    if (_fits(visible, previous.size)) {
      fit();
      return;
    }

    _followCard(camera.value, _nearestCard(previous, visible));
  }

  // Keep only one card in history. A date or family edit can move it while
  // a different branch is open, leaving another person at its old position.
  MapEntry<String, Offset>? _nearestCard(TreePlan previous, Rect visible) {
    final center = visible.center;
    var closest = double.infinity;
    MapEntry<String, Offset>? anchor;
    for (final entry in previous.points.entries) {
      final card = entry.value & const Size(cardWidth, cardHeight);
      if (!visible.overlaps(card)) continue;
      final distance = (card.center - center).distanceSquared;
      if (distance >= closest) continue;
      if (!plan.points.containsKey(entry.key)) continue;
      closest = distance;
      anchor = entry;
    }
    return anchor;
  }

  void _followCard(Matrix4 matrix, MapEntry<String, Offset>? anchor) {
    final current = plan.points[anchor?.key];
    if (anchor == null || current == null || current == anchor.value) {
      camera.value = matrix;
      return;
    }
    final delta = anchor.value - current;
    camera.value = matrix.clone()..translateByDouble(delta.dx, delta.dy, 0, 1);
  }

  bool _hasVisibleCard() {
    final visible = _visibleScene;
    return plan.points.values.any(
      (point) => visible.overlaps(point & const Size(cardWidth, cardHeight)),
    );
  }

  void _frameCurrentView() {
    if (_surname != null) {
      fit();
    } else if (focus == null) {
      openOverview();
    } else {
      _frameSelection(focus!);
    }
  }

  void select(String id) {
    if (!widget.data.people.containsKey(id)) return;
    remember();
    setState(() {
      focus = id;
      _surname = null;
      expanded
        ..clear()
        ..add(id);
      layout();
    });
    _frameSelection(id);
  }

  void _frameSelection(String id) {
    if (frame.isEmpty) return;
    const card = Size(cardWidth, cardHeight);
    final selected = plan.points[id]! & card;
    var nearby = selected;
    var generation = {id};
    final descendants =
        _families.asParent[id]?.any((f) => f.children.isNotEmpty) ?? false;
    final households = descendants ? _families.asParent : _families.asChild;
    for (var depth = 0; depth < 2; depth++) {
      generation = {
        for (final p in generation)
          for (final f in households[p] ?? const <Family>[])
            ...(descendants ? f.children.keys : f.parents),
      };
      for (final p in generation) {
        final point = plan.points[p];
        if (point != null) nearby = nearby.expandToInclude(point & card);
      }
    }

    // Reserve room for the minimap and zoom controls at the bottom.
    final width = math.max(1.0, frame.width - 32);
    final height = math.max(1.0, frame.height - 100);
    double fitScale(Rect bounds) =>
        math.min(width / bounds.width, height / bounds.height);
    final wholeBranch = plan.points.values.fold(
      selected,
      (bounds, p) => bounds.expandToInclude(p & card),
    );
    final target = fitScale(wholeBranch) >= .8 ? wholeBranch : nearby;
    final minScale = frame.width < 550 ? .78 : .5;
    final scale = fitScale(target).clamp(minScale, 1.0);
    // In very wide branches keep the selected card on screen when the
    // complete next generations extend past the left or right edge.
    double center(double desired, double anchor, double space) =>
        desired.clamp(anchor - space, anchor + space);
    final x = center(
      target.center.dx,
      selected.center.dx,
      math.max(0.0, (width / scale - cardWidth) / 2),
    );
    final y = center(
      target.center.dy,
      selected.center.dy,
      math.max(0.0, (height / scale - cardHeight) / 2),
    );
    move(scale, Offset(x, y + 34 / scale));
  }

  void whole() {
    final anchor = focus;
    remember();
    setState(() {
      focus = null;
      _surname = null;
      expanded.clear();
      layout();
    });
    openOverview(anchor);
  }

  void openOverview([String? anchor]) {
    if (frame.isEmpty) return;
    final scale = math.min(
      (frame.width - 24) / plan.size.width,
      (frame.height - 38) / plan.size.height,
    );
    if (scale >= .85) {
      fit();
      return;
    }
    final centerPerson =
        anchor ??
        _families.asParent.keys
            .where(_families.asChild.containsKey)
            .firstOrNull ??
        _families.asParent.keys.firstOrNull;
    final point = plan.points[centerPerson] ?? plan.points.values.firstOrNull;
    if (point != null) {
      move(
        frame.width < 550 ? .86 : 1,
        point + const Offset(cardWidth / 2, cardHeight / 2),
      );
    }
  }

  void back() {
    if (history.isEmpty) return;
    pan.stop();
    _restoring = null;
    final s = history.removeLast();
    setState(() {
      focus = s.id;
      _surname = s.surname;
      expanded
        ..clear()
        ..addAll(s.expanded);
      layout();
    });
    if (s.surname != null && _surname == null) {
      openOverview();
    } else {
      // Wait until the restored heading has been laid out. When the window
      // changed size, keep the same scene centre instead of its old pixel.
      _restoring = s.matrix;
      _followCard(s.matrix, s.anchor);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(_restoring, s.matrix)) return;
        _restoring = null;
        if (s.fittedSize != null &&
            (s.frame != frame || s.fittedSize != plan.size)) {
          fit();
          return;
        }
        if (s.frame != frame) {
          final matrix = camera.value.clone();
          matrix[12] += (frame.width - s.frame.width) / 2;
          matrix[13] += (frame.height - s.frame.height) / 2;
          camera.value = matrix;
        }
        if (!_hasVisibleCard()) _frameCurrentView();
      });
    }
  }

  void expand(String id) {
    if (!plan.points.containsKey(id) || !canExpand(id)) return;
    if (focus == null) {
      select(id);
      return;
    }
    pan.stop();
    remember();
    final prior = plan.points[id];
    setState(() {
      if (!expanded.add(id)) expanded.remove(id);
      layout();
    });
    final current = plan.points[id];
    if (id == focus && expanded.contains(id)) {
      _frameSelection(id);
    } else if (prior != null && current != null) {
      final delta = prior - current;
      camera.value = camera.value.clone()
        ..translateByDouble(delta.dx, delta.dy, 0, 1);
    } else if (focus != null && plan.points[focus] != null && !frame.isEmpty) {
      move(
        camera.value.getMaxScaleOnAxis(),
        plan.points[focus]! + const Offset(cardWidth / 2, cardHeight / 2),
        animate: true,
      );
    }
  }

  void zoom(double factor) {
    final center = camera.toScene(frame.center(Offset.zero));
    move(
      (camera.value.getMaxScaleOnAxis() * factor).clamp(0.0000001, 3),
      center,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.data.people.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_tree_outlined,
                color: Theme.of(context).colorScheme.primary,
                size: 52,
              ),
              const SizedBox(height: 16),
              Text(
                t('Začněte první osobou', 'Start with the first person'),
                style: const TextStyle(fontFamily: 'AtlasSerif', fontSize: 24),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.onNew,
                icon: const Icon(Icons.person_add_alt),
                label: Text(t('Přidat osobu', 'Add person')),
              ),
            ],
          ),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => _tree(context, constraints.maxHeight),
    );
  }

  Widget _toolbar(double height) {
    if (widget.phoneActions case final actions?) {
      return _phoneHeader(actions);
    }
    final toolbar = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      alignment: Alignment.centerLeft,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          IconButton(
            tooltip: t('Zpět', 'Back'),
            onPressed: history.isEmpty ? null : back,
            icon: const Icon(Icons.arrow_back, size: 19),
          ),
          ChoiceChip(
            label: Text(t('Celý rodokmen', 'Whole tree')),
            selected: focus == null && _surname == null,
            onSelected: (_) {
              if (focus != null || _surname != null) whole();
            },
          ),
          ChoiceChip(
            label: Text(t('Větev osoby', 'Person branch')),
            selected: focus != null,
            onSelected: (_) {
              if (focus == null) select(plan.points.keys.first);
            },
          ),
          ChoiceChip(
            avatar: const Icon(Icons.manage_search, size: 19),
            label: Text(t('Podle příjmení', 'By surname')),
            selected: _surname != null,
            onSelected: (_) => _filterSurname(),
          ),
          FilterChip(
            avatar: const Icon(Icons.tonality, size: 18),
            label: Text(t('Ztlumit zemřelé', 'Dim deceased')),
            selected: _dimDeceased,
            onSelected: _setDimDeceased,
          ),
          OutlinedButton.icon(
            onPressed: widget.data.people.length < 2
                ? null
                : widget.onLinkFamily,
            icon: const Icon(Icons.family_restroom),
            label: Text(t('Propojit rodinu', 'Link a family')),
          ),
          if (_selection case final selection?)
            Text(
              '$selection · $_counts',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height * .5),
      child: SingleChildScrollView(primary: false, child: toolbar),
    );
  }

  Widget _tree(BuildContext context, double height) {
    final dark = Theme.of(context).brightness == Brightness.dark,
        color = Theme.of(context).colorScheme;
    return Column(
      children: [
        _toolbar(height),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final next = constraints.biggest;
              final mapSize = next.width >= 700
                  ? const Size(164, 74)
                  : const Size(110, 55);
              void navigateMap(Offset position) => move(
                camera.value.getMaxScaleOnAxis(),
                _MapPainter.scene(plan, mapSize, position),
              );
              if (frame != next) {
                final previous = frame;
                final overview =
                    !previous.isEmpty && focus == null && _surname == null;
                final fitted = overview && _fits(_visibleScene, plan.size);
                frame = next;
                if (_restoring == null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted || _restoring != null) return;
                    if (!overview || focus != null || _surname != null) {
                      _frameCurrentView();
                    } else if (fitted) {
                      fit();
                    } else {
                      // Resize around the spot being read, including rotations
                      // where a different part of a wide tree would be visible.
                      final center = camera.toScene(
                        previous.center(Offset.zero),
                      );
                      move(camera.value.getMaxScaleOnAxis(), center);
                      if (!_hasVisibleCard()) openOverview();
                    }
                  });
                }
              }
              return Stack(
                children: [
                  Positioned.fill(
                    child: InteractiveViewer.builder(
                      onInteractionStart: (_) => pan.stop(),
                      transformationController: camera,
                      minScale: 0.0000001,
                      maxScale: 3,
                      boundaryMargin: const EdgeInsets.all(double.infinity),
                      builder: (context, quad) {
                        final rect = Rect.fromLTRB(
                          quad.point0.x - 220,
                          quad.point0.y - 90,
                          quad.point2.x + 220,
                          quad.point2.y + 90,
                        );
                        final scale = camera.value.getMaxScaleOnAxis();
                        return SizedBox.fromSize(
                          size: plan.size,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: CustomPaint(
                                  painter: _LineArt(
                                    plan,
                                    dark,
                                    scale,
                                    focus,
                                    _hovered,
                                  ),
                                ),
                              ),
                              if (scale < .24 && plan.points.length > 120)
                                Positioned.fill(
                                  child: MouseRegion(
                                    onHover: (event) {
                                      if (focus == null && _surname == null) {
                                        _hovered.value = _overviewPerson(
                                          event.localPosition,
                                        );
                                      }
                                    },
                                    onExit: (_) => _clearHover(),
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTapUp: (tap) {
                                        final id = _overviewPerson(
                                          tap.localPosition,
                                        );
                                        if (id != null) select(id);
                                      },
                                      child: CustomPaint(
                                        painter: _Overview(
                                          plan,
                                          widget.data,
                                          color,
                                          _muted,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                for (final entry in plan.points.entries.where(
                                  (e) => rect.contains(e.value),
                                ))
                                  Positioned(
                                    left: entry.value.dx,
                                    top: entry.value.dy,
                                    width: cardWidth,
                                    height: cardHeight,
                                    child: Builder(
                                      builder: (_) {
                                        final p =
                                                widget.data.people[entry.key]!,
                                            selected = focus == p.id,
                                            years = p.years,
                                            accent = personAccent(p.sex, color);
                                        final card = Material(
                                          color: Color.alphaBlend(
                                            accent.withValues(
                                              alpha: selected ? .18 : .07,
                                            ),
                                            color.surface,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            side: BorderSide(
                                              color: selected
                                                  ? color.primary
                                                  : accent.withValues(
                                                      alpha: .5,
                                                    ),
                                              width: selected ? 2 : 1,
                                            ),
                                          ),
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            onTap: () => select(p.id),
                                            onLongPress: () =>
                                                widget.onActions(p.id),
                                            onSecondaryTap: () =>
                                                widget.onActions(p.id),
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                left: 9,
                                                right: 3,
                                              ),
                                              child: Row(
                                                children: [
                                                  PersonAvatar(
                                                    p,
                                                    t,
                                                    radius: 16,
                                                  ),
                                                  const SizedBox(width: 7),
                                                  Expanded(
                                                    child: Column(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Flexible(
                                                          child: Text(
                                                            p.name,
                                                            maxLines: 2,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style:
                                                                const TextStyle(
                                                                  fontSize: 14,
                                                                  fontFamily: 'AtlasSerif',
                                                                  height: 1.12,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                ),
                                                          ),
                                                        ),
                                                        if (years !=
                                                            '… – …') ...[
                                                          const SizedBox(
                                                            height: 4,
                                                          ),
                                                          Text(
                                                            years,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 11,
                                                              color: color
                                                                  .onSurfaceVariant,
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  ),
                                                  Column(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      _tiny(
                                                        Icons.info_outline,
                                                        t(
                                                          'Karta osoby',
                                                          'Person details',
                                                        ),
                                                        () => widget.onPerson(
                                                          p.id,
                                                        ),
                                                      ),
                                                      if (canExpand(p.id))
                                                        _tiny(
                                                          expanded.contains(
                                                                p.id,
                                                              )
                                                              ? Icons
                                                                    .unfold_less
                                                              : Icons
                                                                    .unfold_more,
                                                          focus == null
                                                              ? t(
                                                                  'Otevřít celou větev osoby',
                                                                  'Open full person branch',
                                                                )
                                                              : expanded
                                                                    .contains(
                                                                      p.id,
                                                                    )
                                                              ? t(
                                                                  'Sbalit větev',
                                                                  'Collapse branch',
                                                                )
                                                              : t(
                                                                  'Rozbalit předky a potomky',
                                                                  'Expand ancestors and descendants',
                                                                ),
                                                          () => expand(p.id),
                                                        ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                        final tile = !_muted.contains(p.id)
                                            ? card
                                            : Semantics(
                                                label: t(
                                                  'Zemřelá osoba',
                                                  'Deceased person',
                                                ),
                                                child: Opacity(
                                                  opacity: .45,
                                                  child: card,
                                                ),
                                              );
                                        if (focus != null || _surname != null) {
                                          return tile;
                                        }
                                        return MouseRegion(
                                          onEnter: (_) => _hovered.value = p.id,
                                          onHover: (_) => _hovered.value = p.id,
                                          onExit: (_) {
                                            if (_hovered.value == p.id) {
                                              _clearHover();
                                            }
                                          },
                                          child: tile,
                                        );
                                      },
                                    ),
                                  ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  if (frame.width >= 315 && frame.height >= 160)
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: Tooltip(
                        message: t(
                          'Přehled stromu · klepnutím nebo tažením přesunout',
                          'Tree overview · tap or drag to navigate',
                        ),
                        child: Material(
                          color: color.surface,
                          elevation: 2,
                          borderRadius: BorderRadius.circular(9),
                          child: Padding(
                            padding: const EdgeInsets.all(5),
                            child: GestureDetector(
                              onPanUpdate: (details) =>
                                  navigateMap(details.localPosition),
                              onTapDown: (details) =>
                                  navigateMap(details.localPosition),
                              child: AnimatedBuilder(
                                animation: camera,
                                builder: (context, _) => CustomPaint(
                                  size: mapSize,
                                  painter: _MapPainter(
                                    plan,
                                    Rect.fromPoints(
                                      camera.toScene(Offset.zero),
                                      camera.toScene(
                                        frame.bottomRight(Offset.zero),
                                      ),
                                    ),
                                    color.primary,
                                    color.tertiary,
                                    _muted,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    bottom: 12,
                    right: 12,
                    child: Material(
                      elevation: 2,
                      color: color.surface,
                      borderRadius: BorderRadius.circular(22),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: t('Oddálit', 'Zoom out'),
                            onPressed: () => zoom(.8),
                            icon: const Icon(Icons.remove),
                          ),
                          IconButton(
                            tooltip: t(
                              'Přizpůsobit obrazovce',
                              'Fit to screen',
                            ),
                            onPressed: fit,
                            icon: const Icon(Icons.fit_screen_outlined),
                          ),
                          IconButton(
                            tooltip: t('Přiblížit', 'Zoom in'),
                            onPressed: () => zoom(1.25),
                            icon: const Icon(Icons.add),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tiny(IconData icon, String hint, VoidCallback action) => Tooltip(
    message: hint,
    child: Semantics(
      button: true,
      label: hint,
      child: InkWell(
        onTap: action,
        child: SizedBox(width: 32, height: 34, child: Icon(icon, size: 17)),
      ),
    ),
  );
}

class _Overview extends CustomPainter {
  _Overview(this.plan, this.data, this.scheme, this.muted);
  final TreePlan plan;
  final Atlas data;
  final ColorScheme scheme;
  final Set<String> muted;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (final entry in plan.points.entries) {
      p.color = muted.contains(entry.key)
          ? scheme.onSurfaceVariant.withValues(alpha: .35)
          : personAccent(data.people[entry.key]!.sex, scheme);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          entry.value & const Size(cardWidth, cardHeight),
          const Radius.circular(9),
        ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_Overview old) =>
      old.plan != plan ||
      old.data != data ||
      old.scheme != scheme ||
      old.muted != muted;
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.plan, this.viewport, this.ink, this.accent, this.muted);
  final TreePlan plan;
  final Rect viewport;
  final Color ink, accent;
  final Set<String> muted;
  static double ratio(TreePlan p, Size extent) =>
      math.min(extent.width / p.size.width, extent.height / p.size.height);
  static Offset origin(TreePlan p, Size extent, double scale) => Offset(
    (extent.width - p.size.width * scale) / 2,
    (extent.height - p.size.height * scale) / 2,
  );
  static Offset scene(TreePlan p, Size extent, Offset local) {
    final scale = ratio(p, extent);
    final point = (local - origin(p, extent, scale)) / scale;
    return Offset(
      point.dx.clamp(0, p.size.width),
      point.dy.clamp(0, p.size.height),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = ratio(plan, size),
        o = origin(plan, size, r),
        pen = Paint()..color = ink.withValues(alpha: .65),
        faint = Paint()..color = ink.withValues(alpha: .22);
    canvas.clipRect(Offset.zero & size);
    for (final point in plan.points.entries) {
      final pos = o + point.value * r;
      canvas.drawRect(
        pos & Size(math.max(1, cardWidth * r), math.max(1, cardHeight * r)),
        muted.contains(point.key) ? faint : pen,
      );
    }
    final world = o & Size(plan.size.width * r, plan.size.height * r);
    final view = Rect.fromPoints(
      o + viewport.topLeft * r,
      o + viewport.bottomRight * r,
    ).intersect(world);
    if (!view.isEmpty) {
      canvas.drawRect(view, Paint()..color = accent.withValues(alpha: .12));
      canvas.drawRect(
        view,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.plan != plan ||
      old.viewport != viewport ||
      old.muted != muted ||
      old.ink != ink ||
      old.accent != accent;
}
