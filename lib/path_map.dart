part of 'course_path.dart';

class _PathMap extends StatefulWidget {
  const _PathMap({
    super.key,
    required this.units,
    required this.course,
    required this.progress,
    required this.active,
    required this.available,
    required this.open,
    required this.indices,
    required this.current,
    required this.completed,
    required this.completion,
  });
  final List<Unit> units;
  final Course course;
  final LearningProgress progress;
  final bool active;
  final bool Function(int) available;
  final ValueChanged<int> open;
  final Map<String, int> indices;
  final int current, completion;
  final int? completed;

  @override
  State<_PathMap> createState() => _PathMapState();
}

class _PathMapState extends State<_PathMap> with TickerProviderStateMixin {
  final scroll = ScrollController(keepScrollOffset: false);
  final outside = ValueNotifier<int>(0);
  late final enter = AnimationController(vsync: this, duration: Motion.slow * 2, value: 1);
  late final reward = AnimationController(vsync: this, duration: Motion.celebrate, value: 1);
  late _Geometry layout;
  bool first = true;
  int arrival = 0;
  bool animate = false;
  bool pending = false;

  @override
  void initState() {
    super.initState();
    scroll.addListener(track);
    schedule();
  }

  @override
  void didUpdateWidget(_PathMap old) {
    super.didUpdateWidget(old);
    startEntrance();
    if (widget.completion != old.completion) {
      pending = true;
      schedule();
    } else if (widget.active && !old.active || old.current != widget.current) {
      schedule();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    animate = Motion.enabled(context);
    startEntrance();
    if (!animate) {
      enter.value = 1;
      reward.value = 1;
    }
  }

  void startEntrance() {
    if (!first || !widget.active) return;
    first = false;
    if (!animate) return;
    arrival = math.max(0, widget.current - 2);
    enter.forward(from: 0);
  }

  void schedule() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !widget.active || !scroll.hasClients) return;
      if (pending && animate) {
        pending = false;
        final completed = widget.completed!;
        if ((layout.centers[completed] - scroll.offset).abs() > scroll.position.viewportDimension) {
          center(completed, instant: true);
        }
        setState(() {
          reward.forward(from: 0);
        });
        reward.addListener(follow);
      } else {
        pending = false;
        center(widget.current);
      }
      track();
    });
  }

  void follow() {
    if (reward.value < .43) return;
    reward.removeListener(follow);
    if (widget.active) center(widget.current);
  }

  void center(int index, {bool instant = false}) {
    if (index < 0 || !scroll.hasClients || index >= layout.centers.length) return;
    final pos = scroll.position;
    final y = layout.centers[index];
    final top = layout.unitTops[index];
    final centered = y - pos.viewportDimension * .46;
    // Keep a section header intact if centering would cut through it and the
    // current lesson can still be shown in full below it.
    final keepHeader =
        centered > top &&
        centered < top + layout.header &&
        y + layout.step / 2 - top <= pos.viewportDimension;
    final offset = (index == 0 || keepHeader ? top : centered).clamp(0.0, pos.maxScrollExtent);
    if ((offset - pos.pixels).abs() < 1) return;
    if (!animate || instant) {
      scroll.jumpTo(offset);
    } else {
      scroll.animateTo(offset, duration: Motion.slow, curve: Motion.ease);
    }
  }

  void track() {
    if (!mounted || widget.current < 0 || !scroll.hasClients) {
      outside.value = 0;
      return;
    }
    final y = layout.centers[widget.current] - scroll.offset;
    outside.value = y < 0
        ? -1
        : y > scroll.position.viewportDimension
        ? 1
        : 0;
  }

  @override
  void dispose() {
    scroll.dispose();
    outside.dispose();
    enter.dispose();
    reward.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      layout = _Geometry(box.maxWidth, scale, widget.units);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) track();
      });
      return Stack(
        children: [
          ListView.builder(
            key: const ValueKey('path-scroll'),
            controller: scroll,
            itemCount: widget.units.length,
            itemExtentBuilder: (i, _) => layout.heights[i],
            itemBuilder: (context, index) => unitView(index),
          ),
          Positioned(
            bottom: Spacing.md,
            left: Spacing.md,
            right: Spacing.md,
            child: Center(
              child: ValueListenableBuilder<int>(
                valueListenable: outside,
                builder: (_, direction, _) => AnimatedSwitcher(
                  duration: Motion.time(context),
                  child: direction == 0
                      ? const SizedBox.shrink()
                      : FilledButton.icon(
                          onPressed: () => center(widget.current),
                          icon: Icon(direction < 0 ? Icons.arrow_upward : Icons.arrow_downward),
                          label: const Text('К текущему уроку'),
                        ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  Widget unitView(int u) {
    final unit = widget.units[u];
    final start = widget.indices[unit.lessons.first.id]!;
    final points = [for (int i = 0; i < unit.lessons.length; i++) layout.point(i)];
    final complete = unit.lessons.where((l) => widget.progress.unlocked(l.id)).length;
    final local = widget.completed == null ? -1 : widget.completed! - start;
    final celebrating = local >= 0 && local < points.length && reward.isAnimating;
    return Column(
      key: ValueKey('path-unit-${unit.id}'),
      children: [
        SizedBox(
          height: layout.header,
          child: _UnitBanner(
            unit: unit,
            index: u,
            course: widget.course,
            progress: widget.progress,
          ),
        ),
        Expanded(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: PathGrid(context.palette, layout.step, layout.top)),
                ),
              ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: PathLinks(
                      context.palette,
                      points,
                      complete,
                      celebrating ? local : null,
                      celebrating ? reward : null,
                    ),
                  ),
                ),
              ),
              for (int i = 1; i < points.length; i += 2)
                Positioned(
                  left:
                      (i % 4 == 1 ? 1 - layout.margin : layout.margin) * layout.w - layout.art / 2,
                  top: points[i].dy - layout.art * .58 - (start + i + 1 == widget.current ? 16 : 0),
                  child: PathDecoration(
                    kind: (layout.firstArt[u] + i ~/ 2) % 6,
                    size: layout.art,
                    scroll: scroll,
                    center: layout.centers[start + i],
                    animate: animate && widget.active,
                  ),
                ),
              for (final (i, lesson) in unit.lessons.indexed)
                ...lessonView(unit, lesson, i, start + i, points[i]),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> lessonView(Unit unit, Lesson lesson, int i, int index, Offset point) {
    final enabled = widget.available(index);
    final stars = widget.progress.stars[lesson.id] ?? -1;
    final current = widget.current == index;
    final done = stars >= 0;
    final state = done
        ? TileState.completed
        : enabled
        ? TileState.current
        : TileState.locked;
    final tileW = layout.tile * (lesson.exam ? 1.13 : 1);
    final right = i % 4 == 0 || i % 4 == 3;
    final width = (i.isOdd ? layout.caption : .46) * layout.w;
    final title = lesson.exam ? 'От ${lesson.passPercent}%' : lesson.title;
    final status = done
        ? stars == 0
              ? 'Зачтено · Повторить'
              : 'Пройден, звёзд: $stars'
        : enabled
        ? 'Доступен'
        : 'Закрыт';
    final VoidCallback? tap = enabled ? () => widget.open(index) : null;
    final unlock = current && widget.completed != null && index == widget.completed! + 1;
    final effect = reward.isAnimating && (index == widget.completed || unlock);
    final icon = lesson.grammar ? Icons.menu_book_rounded : lessonIcon(unit.id, i);
    final tile = RepaintBoundary(
      child: IsometricTile(
        id: lesson.id,
        state: state,
        icon: icon,
        label: 'Урок ${i + 1}. ${lesson.title}. $status',
        width: tileW,
        test: lesson.exam,
        stars: stars,
        onTap: tap,
        celebration: effect ? reward : null,
        unlock: unlock,
        pulse: widget.active && current,
      ),
    );
    Widget reveal(Widget child) {
      if (!enter.isAnimating || index < arrival || index > arrival + 7) return child;
      final start = (index - arrival) * .085;
      final t = enter.drive(CurveTween(curve: Interval(start, start + .38, curve: Motion.ease)));
      return FadeTransition(
        opacity: t,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, .15), end: Offset.zero).animate(t),
          child: child,
        ),
      );
    }

    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.labelLarge!.copyWith(
      height: 1.17,
      fontWeight: FontWeight.w700,
      color: enabled ? context.palette.textPrimary : context.palette.textSecondary,
    );
    // Let FittedBox scale a whole word instead of wrapping its last letters.
    final measure = TextPainter(
      text: TextSpan(text: title, style: titleStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final titleWidth = math.max(width, measure.minIntrinsicWidth.ceilToDouble() + 2);
    measure.dispose();
    return [
      Positioned(
        top: point.dy - layout.step / 2,
        height: layout.step,
        left: right ? layout.w - width - 10 : 10,
        width: width,
        child: reveal(
          ExcludeSemantics(
            child: InkWell(
              onTap: tap,
              borderRadius: Spacing.buttonCorners,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        lesson.exam
                            ? 'Контрольная'
                            : stars == 0
                            ? 'Зачтено'
                            : lesson.grammar
                            ? 'Грамматика'
                            : 'Урок ${i + 1}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall!.copyWith(
                          color: lesson.exam
                              ? context.palette.accent
                              : current
                              ? context.palette.primary
                              : context.palette.textSecondary,
                        ),
                      ),
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: titleWidth),
                          child: Text(title, textAlign: TextAlign.center, style: titleStyle),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        left: point.dx - tileW / 2,
        top: point.dy - tileW * .28,
        child: reveal(
          current
              ? ValueListenableBuilder<int>(
                  valueListenable: outside,
                  child: tile,
                  builder: (_, v, child) => TickerMode(enabled: v == 0, child: child!),
                )
              : tile,
        ),
      ),
    ];
  }
}

class _Geometry {
  _Geometry(this.w, double scale, List<Unit> units) {
    final compact = w < 350 || scale > 1.18;
    caption = compact ? .37 : .27;
    margin = compact ? .095 : .16;
    step = math.max(82 * scale, w * .185);
    header = math.max(122, 112 * scale);
    tile = math.min(w * (compact ? .355 : .395), 214);
    art = math.min(step * .8, w * (compact ? .155 : .205));
    top = tile * .31 + 12 + 22 * scale;
    double y = 0;
    int decorations = 0;
    for (final unit in units) {
      firstArt.add(decorations);
      decorations += unit.lessons.length ~/ 2;
      final height = header + top + step * (unit.lessons.length - 1) + tile * .34 + 32;
      heights.add(height);
      for (int i = 0; i < unit.lessons.length; i++) {
        unitTops.add(y);
        centers.add(y + header + point(i).dy);
      }
      y += height;
    }
  }
  final double w;
  late final double header, step, tile, top, art, margin, caption;
  final firstArt = <int>[];
  final heights = <double>[], centers = <double>[], unitTops = <double>[];
  Offset point(int i) =>
      Offset(w * [.225, caption + .23, .775, .77 - caption][i % 4], top + step * i);
}
