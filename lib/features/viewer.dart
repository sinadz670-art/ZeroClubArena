import 'dart:math';
import '../core/ui.dart';
import 'bracket.dart';
import 'registration.dart';
import 'export_tree.dart';

class BracketView extends ConsumerStatefulWidget {
  final String id;
  final bool full;
  final Matrix4? initial;
  const BracketView(this.id, {super.key, this.full = false, this.initial});
  @override
  ConsumerState<BracketView> createState() => _Viewer();
}

class _Viewer extends ConsumerState<BracketView>
    with SingleTickerProviderStateMixin {
  final transform = TransformationController();
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  Offset tap = Offset.zero;
  Size? area, previousSize;
  Json? state;
  late Tree tree;
  int? highlight;
  @override
  void dispose() {
    pulse.dispose();
    transform.dispose();
    super.dispose();
  }

  double fit(Size area) =>
      min(area.width / tree.size.width, area.height / tree.size.height);
  void reset(Size area, {bool overview = false}) {
    final scale = overview ? fit(area) : fit(area).clamp(.82, 1.18);
    final x = area.width - tree.size.width * scale;
    final y = area.height - tree.size.height * scale;
    transform.value = Matrix4.identity()
      ..translateByDouble(x < 0 ? x : x / 2, y < 0 ? 0 : y / 2, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void zoom() {
    final point = transform.toScene(tap);
    final scale = transform.value.getMaxScaleOnAxis();
    final next = scale < 1.35 ? min(3.0, max(1.1, scale * 1.8)) : fit(area!);
    if (next == fit(area!)) {
      reset(area!, overview: true);
      return;
    }
    transform.value = Matrix4.identity()
      ..translateByDouble(
        tap.dx - point.dx * next,
        tap.dy - point.dy * next,
        0,
        1,
      )
      ..scaleByDouble(next, next, 1, 1);
  }

  Future<void> select(int index) async {
    final result = await resultDialog(
      context,
      ref.read(arena),
      widget.id,
      tree.cup,
      index,
    );
    if (result != null && mounted) {
      highlight = result;
      pulse.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(arena);
    final next = d.cups[widget.id]!;
    if (!identical(state, next)) {
      final current = Cup(next);
      if (state == null || !tree.refresh(current)) {
        tree = Tree(current, {
          for (final m in d.matches.values)
            if (m['cup'] == widget.id && m['game'] != null) m['game'] as int,
        });
      }
      state = next;
    }
    final toolbar = Row(
      children: [
        if (widget.full)
          IconButton(
            tooltip: 'خروج از تمام‌صفحه',
            onPressed: () => Navigator.pop(context, transform.value.clone()),
            icon: const Icon(Icons.close),
          )
        else
          Expanded(
            child: TextButton.icon(
              onPressed: () async {
                final matrix = await Navigator.push<Matrix4>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      body: SafeArea(
                        child: BracketView(
                          widget.id,
                          full: true,
                          initial: transform.value.clone(),
                        ),
                      ),
                    ),
                  ),
                );
                if (mounted && matrix != null) transform.value = matrix;
              },
              icon: const Icon(Icons.fullscreen),
              label: const Text('نمایش تمام‌صفحه'),
            ),
          ),
        if (widget.full)
          Expanded(
            child: Text(
              next['title'],
              style: style(16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        TextButton.icon(
          onPressed: () => exportTree(context, tree),
          icon: const Icon(Icons.ios_share, size: 19),
          label: const Text('خروجی برکت'),
        ),
      ],
    );
    return Column(
      children: [
        toolbar,
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              if (area == null && widget.initial != null) {
                transform.value = widget.initial!;
                if (tree.size.width * transform.value.getMaxScaleOnAxis() <=
                    size.width) {
                  reset(size, overview: true);
                }
              } else if (area != size) {
                reset(
                  size,
                  overview:
                      fit(size) >= .60 ||
                      widget.full &&
                          size.width > size.height &&
                          fit(size) >= .4,
                );
              } else if (previousSize != tree.size &&
                  (transform.value.getMaxScaleOnAxis() -
                              min(
                                size.width / previousSize!.width,
                                size.height / previousSize!.height,
                              ))
                          .abs() <
                      .001) {
                reset(size, overview: true);
              } else if (previousSize != tree.size) {
                final dx =
                    (previousSize!.width - tree.size.width) *
                    transform.value.getMaxScaleOnAxis();
                transform.value = transform.value.clone()
                  ..setEntry(0, 3, transform.value.entry(0, 3) + dx);
              }
              area = size;
              previousSize = tree.size;
              return Stack(
                children: [
                  Positioned.fill(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: InteractiveViewer(
                        key: const ValueKey('unified-tree'),
                        transformationController: transform,
                        constrained: false,
                        boundaryMargin: EdgeInsets.all(
                          max(size.width, size.height),
                        ),
                        minScale: min(.1, fit(size)),
                        maxScale: 5,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTapDown: (p) =>
                              tap = MatrixUtils.transformPoint(
                                transform.value,
                                p.localPosition,
                              ),
                          onDoubleTap: zoom,
                          onTapUp: (p) {
                            final i = tree.at(p.localPosition);
                            if (i != null) select(i);
                          },
                          child: AnimatedBuilder(
                            animation: pulse,
                            builder: (_, _) => CustomPaint(
                              size: tree.size,
                              painter: _Frame(
                                tree,
                                highlight,
                                sin(pi * pulse.value),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 6,
                    left: 6,
                    child: Material(
                      color: const Color(0xf0222620),
                      borderRadius: BorderRadius.circular(24),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'نمایش کل جدول',
                            icon: const Icon(Icons.fit_screen_outlined),
                            onPressed: () => reset(size, overview: true),
                          ),
                          IconButton(
                            tooltip: 'بازگشت به شروع',
                            icon: const Icon(Icons.restart_alt),
                            onPressed: () => reset(size),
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
}

class _Frame extends CustomPainter {
  final Tree tree;
  final int? index;
  final double value;
  final Json snapshot;
  _Frame(this.tree, this.index, this.value) : snapshot = tree.cup.data;
  @override
  void paint(Canvas canvas, Size size) {
    tree.flash = index;
    tree.pulse = value;
    tree.paint(canvas, size);
    tree.flash = null;
    tree.pulse = 0;
  }

  @override
  bool shouldRepaint(_Frame old) =>
      snapshot != old.snapshot ||
      tree != old.tree ||
      value != old.value ||
      index != old.index;
}
