import 'dart:math';
import '../core/ui.dart';

void paintLine(
  Canvas canvas,
  String text,
  Offset offset,
  double width,
  TextStyle style,
) {
  final label = TextPainter(
    text: TextSpan(
      text: text,
      style: style.copyWith(fontFamily: 'Vazirmatn'),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.right,
    maxLines: 1,
    ellipsis: '…',
  )..layout(minWidth: width, maxWidth: width);
  label.paint(canvas, offset);
  label.dispose();
}

class _Card {
  final Rect rect;
  final Json? game;
  final String title;
  final List<String> lines;
  final bool finalStage;
  const _Card(
    this.rect,
    this.title, {
    this.game,
    this.lines = const [],
    this.finalStage = false,
  });
}

/// Logical coordinates are shared by hit-testing, the viewer and tiled exports.
class Tree extends CustomPainter {
  static const pitch = 228.0, slot = 116.0, width = 184.0;
  Cup cup;
  final Map<int, int> _edgeGames = {};
  bool refresh(Cup next) {
    if (!cup.fixed ||
        !next.fixed ||
        next.data["seed"] != cup.data["seed"] ||
        cup.data["survivors"] != null ||
        next.data["survivors"] != null) {
      return false;
    }
    for (final id in cup.data["roots"]) {
      if (cup.games[id]["win"] != next.games[id]["win"]) return false;
    }
    cup = next;
    return true;
  }

  final Set<int> started;
  final List<_Card> _cards = [];
  final Map<int, Rect> rects = {};
  final List<(Path, Color)> _edges = [];
  final List<(Offset, String)> _headers = [];
  late final Size size;
  late final Rect champion;
  late final double opening;
  int? flash;
  double pulse = 0;
  Tree(this.cup, this.started) {
    final widths = List.generate(
      cup.lives,
      (b) => cup.fixed
          ? max(1, capacity(cup.branchTeams(b).length) ~/ 2)
          : (cup.n + 1) ~/ 2,
    );
    final widest = widths.reduce(max);
    int rounds = 1;
    for (int n = widest; n > 1; n = (n + 1) ~/ 2) {
      rounds++;
    }
    final league = cup.data['format'] == 'لیگ';
    final finals = cup.finals;
    final matches = finals.where((g) => !g['duel']).toList();
    final duels = finals.where((g) => g['duel']).toList();
    final semis = matches.isNotEmpty && matches.first['semi'] == true;
    final hasFinal = cup.lives > 1;
    final extra = hasFinal
        ? (league || semis ? 3 : 1 + max(1, matches.length))
        : 0;
    opening = 24 + (rounds + extra) * pitch;
    final lanes = slot * widths.reduce((a, b) => a + b) + 44.0 * cup.lives;
    final total = max(
      lanes,
      hasFinal ? max(330.0, slot * matches.length + 76) : 205.0,
    );
    size = Size(opening + width + 24, 112 + total);
    final middle = 94 + total / 2;
    champion = Rect.fromCenter(
      center: Offset(24 + width / 2, middle),
      width: width,
      height: 108,
    );
    final qualifiers = <Rect>[];
    for (int b = 0; b < cup.lives; b++) {
      final first = widths[b];
      final top =
          94 +
          (total - lanes) / 2 +
          b * 44 +
          slot * widths.take(b).fold<int>(0, (a, b) => a + b);
      final depth = cup.fixed ? first.bitLength : rounds;
      final branch = cup.games.where((g) => g['b'] == b).toList();
      // Order siblings by their real destination when a later bye is drawn.
      // This changes visual positions only, never the stored draw.
      final columns = List.generate(
        depth,
        (r) => branch.where((g) => g['r'] == r + 1).toList(),
      );
      for (int k = depth - 1; !cup.fixed && k > 0; k--) {
        if (columns[k].isEmpty) {
          continue;
        }
        final byWinner = {for (final g in columns[k - 1]) g['win']: g};
        columns[k - 1] = [
          for (final g in columns[k])
            for (final e in g['p']) byWinner[e]!,
        ];
      }
      int count = first;
      List<Rect> sources = [];
      List prior = [];
      for (int r = 1; r <= depth; r++) {
        final x = opening - (rounds - depth + r - 1) * pitch;
        _headers.add((
          Offset(x, top),
          r == 1
              ? cup.lives == 1
                    ? 'دور اول'
                    : 'شاخه ${fa(b + 1)}'
              : r == depth
              ? 'نهایی شاخه'
              : 'دور ${fa(r)}',
        ));
        final games = columns[r - 1];
        final destByEntry = {
          for (final (i, g) in games.indexed)
            for (final e in g['p']) e: i,
        };
        final next = <Rect>[];
        for (int i = 0; i < count; i++) {
          final Json? g = i < games.length ? games[i] : null;
          final y = top + 34 + (i + .5) * slot * first / count;
          final rect = Rect.fromCenter(
            center: Offset(x + width / 2, y),
            width: width,
            height: 94,
          );
          next.add(rect);
          _add(
            _Card(
              rect,
              g == null
                  ? 'دور بعد'
                  : g['p'].length == 1
                  ? 'استراحت'
                  : g['win'] != null
                  ? 'پایان‌یافته'
                  : started.contains(g['id'])
                  ? 'در جریان'
                  : 'ثبت نتیجه',
              game: g,
            ),
          );
        }
        if (sources.isNotEmpty) {
          if (games.isEmpty && sources.length.isOdd) {
            // A later bye is chosen only after the previous round ends.
            bus(sources, next, edge);
          } else {
            for (int j = 0; j < sources.length; j++) {
              final winner = prior.isEmpty ? null : prior[j]['win'];
              final dest = cup.fixed || games.isEmpty
                  ? j ~/ 2
                  : destByEntry[winner] ?? -1;
              if (dest >= 0) {
                if (cup.fixed) _edgeGames[_edges.length] = prior[j]['id'];
                link(sources[j], next[dest], winner == null ? edge : green);
              }
            }
          }
        }
        sources = next;
        prior = games;
        count = (count + 1) ~/ 2;
      }
      qualifiers.add(sources.single);
    }
    if (!hasFinal) {
      link(
        qualifiers.single,
        champion,
        cup.data['champ'] == null ? edge : gold,
      );
      return;
    }
    final hubX = 24 + extra * pitch;
    final alive = cup.data['alive'] ?? cup.data['survivors'];
    final hub = Rect.fromCenter(
      center: Offset(hubX + width / 2, middle),
      width: width,
      height: 50 + cup.lives * 32.0,
    );
    final standings = <String>[];
    for (int i = 0; i < cup.lives; i++) {
      final entry = cup.data['survivors']?[i];
      if (entry == null) {
        final last = cup.games.lastWhere((g) => g['b'] == i);
        final ready = branchFinished(i);
        standings.add(
          ready ? cup.label(last['win']) : 'برنده حساب ${fa(i + 1)}',
        );
      } else if (league) {
        standings.add(
          '${cup.name(entry)}   •   ${matches.where((g) => g['win'] == entry).length} برد',
        );
      } else {
        standings.add(
          '${cup.label(entry)}${alive.contains(entry) ? '' : '   ×'}',
        );
      }
    }
    _add(
      _Card(
        hub,
        league ? 'جدول لیگ' : cup.data['format'] ?? 'راه‌یافتگان',
        lines: standings,
        finalStage: true,
      ),
    );
    for (int i = 0; i < qualifiers.length; i++) {
      link(
        qualifiers[i],
        hub,
        branchFinished(i) ? green : edge,
        toY: hub.top + 54 + i * 32,
      );
    }
    if (matches.isEmpty && cup.data['champ'] != null) {
      link(hub, champion, gold);
      return;
    }
    if (semis) {
      final nodes = <Rect>[];
      for (int i = 0; i < 2; i++) {
        final rect = Rect.fromCenter(
          center: Offset(hub.center.dx - pitch, middle + (i - .5) * slot),
          width: width,
          height: 94,
        );
        _add(
          _Card(
            rect,
            'نیمه‌نهایی • ${fa(i + 1)}',
            game: matches[i],
            finalStage: true,
          ),
        );
        nodes.add(rect);
        link(hub, rect, gold);
      }
      final direct = matches.length == 2 && cup.data['champ'] != null;
      final last = direct
          ? champion
          : Rect.fromCenter(
              center: Offset(champion.center.dx + pitch, middle),
              width: width,
              height: 94,
            );
      if (!direct) {
        _add(
          _Card(
            last,
            'فینال',
            game: matches.length == 3 ? matches.last : null,
            finalStage: true,
            lines: [
              for (final g in matches.take(2))
                g['win'] == null ? 'در انتظار برنده' : cup.label(g['win']),
            ],
          ),
        );
        link(last, champion, cup.data['champ'] == null ? edge : gold);
      }
      for (int i = 0; i < 2; i++) {
        link(nodes[i], last, matches[i]['win'] == null ? edge : gold);
      }
      return;
    }
    final nodes = <Rect>[];
    final length = max(matches.length, 1);
    for (int i = 0; i < length; i++) {
      final Json? g = matches.isEmpty ? null : matches[i];
      final rect = Rect.fromCenter(
        center: Offset(
          hub.left - pitch * (league ? 1 : i + 1) + width / 2,
          league ? middle + (i - (length - 1) / 2) * slot : middle,
        ),
        width: width,
        height: 94,
      );
      _add(
        _Card(
          rect,
          league ? 'لیگ • ${fa(i + 1)}' : 'فینال • ${fa(i + 1)}',
          game: g,
          finalStage: true,
        ),
      );
      nodes.add(rect);
    }
    if (league) {
      bus([hub], nodes, gold);
    } else {
      for (int i = 0; i < nodes.length; i++) {
        link(
          i == 0 ? hub : nodes[i - 1],
          nodes[i],
          matches.isEmpty ? edge : gold,
        );
      }
    }
    if (league) {
      final Json? g = duels.isEmpty ? null : duels.first;
      final duel = Rect.fromCenter(
        center: Offset(24 + pitch + width / 2, middle),
        width: width,
        height: g == null ? 94.0 : 42.0 + (g['p'] as List).length * 28.0,
      );
      _add(
        _Card(
          duel,
          g == null ? 'نتیجه لیگ' : 'دوئل قهرمانی',
          game: g,
          finalStage: true,
          lines: g != null
              ? []
              : [
                  cup.data['champ'] == null
                      ? 'در انتظار نتایج'
                      : cup.data['names'][cup.data['champ']],
                ],
        ),
      );
      bus(nodes, [duel], gold);
      link(duel, champion, cup.data['champ'] == null ? edge : gold);
    } else {
      link(nodes.last, champion, cup.data['champ'] == null ? edge : gold);
    }
  }
  bool branchFinished(int b) =>
      cup.games.where((g) => g['b'] == b).every((g) => g['win'] != null);
  void _add(_Card node) {
    _cards.add(node);
    if (node.game != null) rects[node.game!['id']] = node.rect;
  }

  int? at(Offset p) {
    for (final item in rects.entries) {
      if (item.value.contains(p) && cup.ready(cup.games[item.key])) {
        return item.key;
      }
    }
    return null;
  }

  void link(Rect a, Rect b, Color color, {double? toY}) {
    final y = toY ?? b.center.dy;
    _edges.add((
      Path()
        ..moveTo(a.left, a.center.dy)
        ..cubicTo(a.left - 32, a.center.dy, b.right + 32, y, b.right, y),
      color,
    ));
  }

  void bus(List<Rect> from, List<Rect> to, Color color) {
    final mid = (from.first.left + to.first.right) / 2;
    final path = Path();
    final all = [...from, ...to].map((r) => r.center.dy);
    path
      ..moveTo(mid, all.reduce(min))
      ..lineTo(mid, all.reduce(max));
    for (final r in from) {
      path
        ..moveTo(r.left, r.center.dy)
        ..lineTo(mid, r.center.dy);
    }
    for (final r in to) {
      path
        ..moveTo(mid, r.center.dy)
        ..lineTo(r.right, r.center.dy);
    }
    _edges.add((path, color));
  }

  void rounded(Canvas c, Rect r, Color fill, Color line, {double weight = 1}) {
    final shape = RRect.fromRectAndRadius(r, const Radius.circular(13));
    c.drawRRect(shape, Paint()..color = fill);
    c.drawRRect(
      shape,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = weight,
    );
  }

  @override
  void paint(Canvas c, Size size) {
    final clip = c.getLocalClipBounds();
    c.drawRect(Offset.zero & size, Paint()..color = ink);
    paintLine(
      c,
      cup.data['title'] ?? 'جام زیرو کلاب',
      Offset(max(214.0, size.width - 530), 14),
      min(504.0, size.width - 240),
      style(23),
    );
    paintLine(
      c,
      fa(cup.data['date'] ?? ''),
      Offset(size.width - 300, 52),
      274,
      style(14, dim),
    );
    paintLine(
      c,
      'ZERO CLUB   /   ARENA',
      const Offset(16, 25),
      190,
      style(17, green),
    );
    c.drawLine(
      const Offset(24, 80),
      Offset(size.width - 24, 80),
      Paint()..color = edge,
    );
    for (final (index, (path, base)) in _edges.indexed) {
      final id = _edgeGames[index];
      final color = id == null
          ? base
          : cup.games[id]['win'] == null
          ? edge
          : green;
      c.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = color == edge ? 1.6 : 2
          ..color = color == edge
              ? const Color(0xff53594e)
              : color.withValues(alpha: .68),
      );
    }
    for (final (pos, label) in _headers) {
      if (clip.overlaps(pos & const Size(width, 35))) {
        paintLine(c, label, pos, width, style(14, dim));
      }
    }
    for (final node in _cards) {
      final r = node.rect;
      if (!clip.overlaps(r.inflate(10))) continue;
      final Json? g = node.game == null ? null : cup.games[node.game!['id']];
      final active = g != null && cup.ready(g) && g['win'] == null;
      final accent = node.finalStage ? gold : green;
      final highlight =
          flash != null &&
          flash! < cup.games.length &&
          g != null &&
          (g['id'] == flash || g['p'].contains(cup.games[flash!]['win']));
      if (highlight && pulse > 0) {
        rounded(
          c,
          r.inflate(pulse * 5),
          ink,
          accent.withValues(alpha: pulse),
          weight: 2,
        );
      }
      rounded(
        c,
        r,
        node.finalStage ? const Color(0xff211e15) : panel,
        node.finalStage
            ? const Color(0xff806637)
            : active
            ? const Color(0xff586c39)
            : edge,
      );
      paintLine(
        c,
        g == null || node.finalStage
            ? node.title
            : g['autoQualify'] == true
            ? 'صعود خودکار'
            : g['p'].length == 1
            ? 'استراحت'
            : !cup.ready(g)
            ? 'در انتظار صعود'
            : g['win'] != null
            ? 'پایان‌یافته'
            : started.contains(g['id'])
            ? 'در جریان'
            : 'ثبت نتیجه',
        Offset(r.left + 10, r.top + 5),
        r.width - 22,
        style(
          11,
          node.finalStage
              ? gold
              : active
              ? green
              : dim,
        ),
      );
      c.drawCircle(
        Offset(r.left + 14, r.top + 14),
        3,
        Paint()..color = g == null ? dim : accent,
      );
      if (g == null) {
        final values = node.lines.isEmpty ? ['در انتظار صعود'] : node.lines;
        for (int i = 0; i < values.length; i++) {
          paintLine(
            c,
            fa(values[i]),
            Offset(
              r.left + 10,
              r.top + (values.length == 1 ? 39 : 38) + i * 32,
            ),
            r.width - 22,
            style(14, node.finalStage ? cream : dim),
          );
        }
        continue;
      }
      final List seats = g['p'];
      for (int i = 0; i < seats.length; i++) {
        final e = seats[i];
        if (e == null) {
          paintLine(
            c,
            'در انتظار برنده',
            Offset(r.left + 10, r.top + 28 + i * 29),
            r.width - 22,
            style(13, dim),
          );
          continue;
        }
        final won = g['win'] == e;
        final color = won
            ? accent
            : g['win'] != null
            ? dim
            : cream;
        final y = r.top + 28 + i * 29;
        if (won) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(r.left + 5, y - 1, r.width - 10, 27),
              const Radius.circular(6),
            ),
            Paint()..color = accent.withValues(alpha: .10),
          );
        }
        final score = (g['scores'] ?? []).isEmpty
            ? (won ? '✓' : '–')
            : fa(g['scores'][i]);
        paintLine(
          c,
          score,
          Offset(r.left + 4, y),
          39,
          style(score.length > 3 ? 10 : 15, color),
        );
        paintLine(
          c,
          fa(cup.lives > 1 ? cup.label(e) : cup.name(e)),
          Offset(r.left + 48, y),
          r.width - 59,
          style(15, color),
        );
      }
      if (seats.length == 1) {
        paintLine(
          c,
          g['autoQualify'] == true ? 'شاخه تک‌تیمی' : 'صعود مستقیم',
          Offset(r.left + 8, r.top + 57),
          r.width - 20,
          style(12, dim),
        );
      }
    }
    rounded(c, champion, const Color(0xff282212), gold, weight: 1.6);
    final pos = champion.topLeft;
    final crown = Path()
      ..moveTo(0, 5)
      ..lineTo(9, 10)
      ..lineTo(15, 0)
      ..lineTo(21, 10)
      ..lineTo(30, 5)
      ..lineTo(26, 21)
      ..lineTo(4, 21)
      ..close();
    c.drawPath(crown.shift(pos + const Offset(16, 17)), Paint()..color = gold);
    paintLine(c, 'قهرمان', pos + const Offset(12, 14), 156, style(16, gold));
    final winner = cup.data['champ'];
    paintLine(
      c,
      winner == null ? 'در انتظار نتیجه' : cup.data['names'][winner],
      pos + const Offset(12, 57),
      156,
      style(18, winner == null ? dim : cream),
    );
  }

  @override
  bool shouldRepaint(Tree old) => true;
}
