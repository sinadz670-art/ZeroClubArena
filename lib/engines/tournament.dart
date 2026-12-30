import 'dart:math';
import 'game.dart';
import 'draw.dart';
export 'draw.dart';

Json finances(int teams, int accounts, int fee, int percent) {
  check(
    teams >= 2 &&
        teams <= 1024 &&
        accounts >= 1 &&
        accounts <= 4 &&
        fee >= 0 &&
        fee <= 1000000000000 &&
        percent >= 0 &&
        percent <= 100,
  );
  final total = teams * fee, cut = total * percent ~/ 100;
  return {
    'teams': teams,
    'entries': teams * accounts,
    'fee': fee,
    'percent': percent,
    'total': total,
    'cut': cut,
    'prize': total - cut,
  };
}

// Retained for exact replay of previously saved tournaments.
List<List<Pair>> legacyDraw(int n, int lives, int seed) {
  check(n >= 2 && n <= 1024 && lives >= 1 && lives <= 4);
  check(
    lives <= n - (n.isEven ? 1 : 0),
    'حریف یا استراحت تکراری می‌شود. تعداد حساب را به ${n - (n.isEven ? 1 : 0)} یا کمتر کاهش دهید.',
  );
  final rng = Random(seed);
  final ring = List.generate(n, (i) => i)..shuffle(rng);
  if (n.isOdd) ring.add(-1);
  final picks = List.generate(ring.length - 1, (i) => i)..shuffle(rng);
  final seen = <int>{}, byes = <int>{};
  return List.generate(lives, (b) {
    final r = picks[b], m = ring.length - 1;
    int at(int i) => i == 0 ? ring[0] : ring[1 + (i - 1 + r) % m];
    final pairs = <Pair>[];
    for (int i = 0; i < ring.length ~/ 2; i++) {
      final a = at(i), c = at(m - i);
      if (a < 0 || c < 0) {
        check(byes.add(max(a, c)));
        pairs.add([max(a, c)]);
      } else {
        check(a != c && seen.add(min(a, c) * n + max(a, c)));
        pairs.add(rng.nextBool() ? [a, c] : [c, a]);
      }
    }
    check(pairs.expand((p) => p).toSet().length == n);
    return pairs..shuffle(rng);
  });
}

class Cup {
  bool get knockout => data['knockout'] == true;
  final Json data;
  Cup(this.data);
  int get n => data['names'].length;
  int get lives => data['lives'];
  bool get fixed => data['roots'] != null;
  bool get started => games.any((g) => g['p'].length > 1 && g['win'] != null);
  List<int> get counts => data['counts'] == null
      ? List.filled(n, lives)
      : List<int>.from(data['counts']);
  bool ready(Json g) => g['p'].length >= 2 && !g['p'].contains(null);
  List<int> branchTeams(int b) =>
      fixed ? List<int>.from(data['groups'][b]) : List.generate(n, (i) => i);
  List get games => data['games'];
  List get finals => games.where((g) => g['b'] == -1).toList();
  int team(int entry) => entry % n;
  String name(int entry) => data['names'][team(entry)];
  String label(int entry) => '${name(entry)} · ${1 + entry ~/ n}';
  static Cup create(
    Json options, {
    bool legacy = false,
    bool previous = false,
  }) {
    final c = Cup(copy(options));
    final names = c.data['names'] as List;
    check(
      names.toSet().length == names.length &&
          names.every((e) => e.trim().isNotEmpty),
      'نام تیم‌ها باید یکتا باشد',
    );
    if (!legacy) {
      final counts = c.counts;
      check(counts.length == c.n && counts.every((v) => v >= 1 && v <= 4));
      if (!previous) {
        check(
          counts.every(accountChoices.contains),
          'تعداد حساب مجاز ۱، ۲ یا ۴ است',
        );
        c.data['knockout'] = true;
        c.data.remove('priority');
      }
      c.data['lives'] = counts.reduce(max);
      c.data['counts'] = counts;
    }
    c.data['money'] = finances(
      c.n,
      c.lives,
      options['fee'],
      options['percent'],
    );
    c.data['games'] = [];
    if (!legacy) {
      final plan = (previous ? historicalDraw : planDraw)(
        c.counts,
        options['seed'],
      );
      check(
        !plan.warning || options['approved'] == true,
        'تأیید شرایط قرعه لازم است',
      );
      c.data['money']['entries'] = c.counts.reduce((a, b) => a + b);
      c.data['groups'] = [
        for (final group in plan.groups) group.expand((p) => p).toList(),
      ];
      final roots = <int>[];
      c.data['roots'] = roots;
      for (final (b, group) in plan.groups.indexed) {
        var ids = <int>[];
        for (final p in group) {
          ids.add(c.games.length);
          c.add(b, 1, [for (final t in p) b * c.n + t]);
          if (group.length == 1 && p.length == 1) {
            c.games.last['autoQualify'] = true;
          }
        }
        for (int r = 2; ids.length > 1; r++) {
          final parents = <int>[];
          for (int j = 0; j < ids.length; j += 2) {
            final parent = c.games.length;
            parents.add(parent);
            c.add(b, r, []);
            final g = c.games[parent];
            g['p'] = <int?>[null, null];
            for (int slot = 0; slot < 2; slot++) {
              final child = c.games[ids[j + slot]];
              child['next'] = parent;
              child['slot'] = slot;
              g['p'][slot] = child['win'];
            }
          }
          ids = parents;
        }
        roots.add(ids.single);
      }
      c.qualify();
      return c;
    }
    final rounds = legacyDraw(c.n, c.lives, options['seed']);
    for (int b = 0; b < c.lives; b++) {
      for (final p in rounds[b]) {
        c.add(b, 1, [for (final t in p) t + c.n * b]);
      }
    }
    return c;
  }

  void add(int b, int r, Pair p, {bool duel = false}) {
    check(p.map(team).toSet().length == p.length);
    games.add({
      'id': games.length,
      'b': b,
      'r': r,
      'p': p,
      'duel': duel,
      'win': p.length == 1 ? p.first : null,
    });
  }

  void qualify() {
    final roots = data['roots'] as List;
    if (roots.length != lives || roots.any((id) => games[id]['win'] == null)) {
      return;
    }
    data['survivors'] = [for (final id in roots) games[id]['win']];
    stage();
    final List held = data.remove('heldLeague') ?? [];
    if (data['format'] == 'لیگ' && held.isNotEmpty) {
      for (final g in finals) {
        for (final old in held) {
          if (old['p'][0] == g['p'][0] && old['p'][1] == g['p'][1]) {
            finish(g['id'], g['p'].indexOf(old['win']), old['scores'] ?? []);
            break;
          }
        }
      }
    }
  }

  void finish(int id, int side, List scores) {
    final g = games[id];
    check(
      ready(g) &&
          data['champ'] == null &&
          g['win'] == null &&
          side >= 0 &&
          side < g['p'].length,
    );
    g['win'] = g['p'][side];
    g['scores'] = scores;
    if (g['b'] == -1) {
      if (g['duel']) {
        data['champ'] = team(g['win']);
        return;
      }
      stage();
      return;
    }
    if (fixed) {
      if (g['next'] != null) {
        final parent = games[g['next']];
        parent['p'][g['slot']] = g['win'];
      } else {
        qualify();
      }
      return;
    }
    final round = games
        .where((a) => a['b'] == g['b'] && a['r'] == g['r'])
        .toList();
    if (round.any((a) => a['win'] == null)) return;
    final remaining = round.map<int>((a) => a['win']).toList();
    if (remaining.length > 1) {
      final rng = Random(data['seed'] + idOf(round.first) * 131);
      if (remaining.length.isOdd) {
        final prior = <int, int>{};
        for (final a in games) {
          if (a['p'].length == 1) {
            prior.update(a['win'], (v) => v + 1, ifAbsent: () => 1);
          }
        }
        final least = remaining.map((e) => prior[e] ?? 0).reduce(min);
        final bye =
            (remaining.where((e) => (prior[e] ?? 0) == least).toList()
                  ..shuffle(rng))
                .first;
        remaining.remove(bye);
        add(g['b'], g['r'] + 1, [bye]);
      }
      for (int i = 0; i < remaining.length; i += 2) {
        add(g['b'], g['r'] + 1, remaining.sublist(i, i + 2));
      }
    } else if (games.every((a) => a['win'] != null)) {
      data['survivors'] = [
        for (int b = 0; b < lives; b++)
          games.lastWhere((a) => a['b'] == b)['win'],
      ];
      stage();
    }
  }

  int idOf(Json game) => game['id'];
  void knockoutStage(List<int> entries) {
    final gamesPlayed = finals;
    final alive = [...entries];
    for (final g in gamesPlayed) {
      if (g['win'] != null) {
        alive.removeWhere((e) => g['p'].contains(e) && e != g['win']);
      }
    }
    data['alive'] = alive;
    data['format'] = 'حذفی';
    if (alive.map(team).toSet().length == 1) {
      data['champ'] = team(alive.first);
      return;
    }
    if (gamesPlayed.any((g) => g['win'] == null)) return;
    if (entries.length == 4 && gamesPlayed.isEmpty) {
      // Sample uniformly from the three possible perfect matchings.
      final valid = <List<Pair>>[];
      for (int i = 1; i < 4; i++) {
        final first = [entries.first, entries[i]];
        final other = entries.where((e) => !first.contains(e)).toList();
        if (team(first.first) != team(first.last) &&
            team(other.first) != team(other.last)) {
          valid.add([first, other]);
        }
      }
      if (valid.isNotEmpty) {
        final rng = Random(data['seed']);
        for (final pair in valid[rng.nextInt(valid.length)]..shuffle(rng)) {
          add(-1, 1, pair..shuffle(rng));
          finals.last['semi'] = true;
        }
        return;
      }
    }
    // A 3+1 series continues only while the lone challenger survives.
    final a = alive.first;
    add(
      -1,
      gamesPlayed.isNotEmpty && gamesPlayed.first['semi'] == true
          ? 2
          : gamesPlayed.length + 1,
      [a, alive.firstWhere((e) => team(e) != team(a))],
    );
  }

  void stage() {
    final entries = List<int>.from(data['survivors']);
    if (knockout) {
      knockoutStage(entries);
      return;
    }
    final distinct = entries.map(team).toSet();
    if (distinct.length == 1) {
      data['champ'] = distinct.first;
      return;
    }
    final f = finals;
    if (distinct.length == entries.length && entries.length >= 3) {
      data['format'] = 'لیگ';
      if (f.isEmpty) {
        for (int i = 0; i < entries.length; i++) {
          for (int j = i + 1; j < entries.length; j++) {
            add(-1, 1, [entries[i], entries[j]]);
          }
        }
        return;
      }
      if (f.any((a) => a['win'] == null)) return;
      int wins(int e) => f.where((a) => a['win'] == e).length;
      final top = entries.map(wins).reduce(max);
      final tied = entries.where((e) => wins(e) == top).toList();
      if (tied.length == 1) {
        data['champ'] = team(tied.first);
      } else {
        add(-1, 2, tied, duel: true);
      }
      return;
    }
    data['format'] = 'حذفی حساب‌ها';
    final played = <int, int>{}, last = <int, int>{};
    for (final g in f) {
      for (final int e in g['p']) {
        if (e != g['win']) entries.remove(e);
        played.update(team(e), (v) => v + 1, ifAbsent: () => 1);
        last[team(e)] = g['id'];
      }
    }
    data['alive'] = entries;
    if (entries.map(team).toSet().length == 1) {
      data['champ'] = team(entries.first);
      return;
    }
    int rank(int e) {
      final t = team(e);
      return (played[t] ?? 0) * 100 +
          (last[t] ?? -1) +
          (distinct.length > 2 && data['priority'] == true
              ? -1000 * entries.where((a) => team(a) == t).length
              : 0);
    }

    entries.sort((a, b) => rank(a).compareTo(rank(b)));
    add(-1, f.length + 1, [
      entries.first,
      entries.firstWhere((e) => team(e) != team(entries.first)),
    ]);
  }
}
