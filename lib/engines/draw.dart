import 'dart:math';
import 'game.dart';

int capacity(int teams) => 1 << (teams - 1).bitLength;
typedef Pair = List<int>;
typedef Opening = List<List<Pair>>;

int _key(int a, int b) => min(a, b) * 1024 + max(a, b);

class DrawPlan {
  final Opening groups;
  final List<int> repeatedByes = [];
  final List<Pair> repeatedPairs = [];
  final List<int> singles = [];
  final List<int> loads;
  DrawPlan(this.groups, int n) : loads = List.filled(n, 0) {
    final seen = <int>{};
    for (final group in groups) {
      if (group.length == 1 && group.single.length == 1) {
        singles.add(group.single.first);
        continue;
      }
      for (final p in group) {
        if (p.length == 1) {
          if (++loads[p.first] > 1) repeatedByes.add(p.first);
        } else if (!seen.add(_key(p.first, p.last))) {
          repeatedPairs.add(p);
        }
      }
    }
  }
  bool get warning =>
      repeatedByes.isNotEmpty || repeatedPairs.isNotEmpty || singles.isNotEmpty;
  String explain(List names) {
    String listing(Iterable items) =>
        items.take(8).join('، ') + (items.length > 8 ? ' …' : '');
    return [
      if (singles.isNotEmpty)
        'شاخه تک‌تیمی • صعود خودکار بدون بازی برای ${listing(singles.map((t) => names[t]))}',
      if (repeatedByes.isNotEmpty)
        'با این تعداد حساب و ظرفیت شاخه‌ها، ${repeatedByes.length} استراحت تکراری در دور اول لازم است. تیم‌ها • ${listing(repeatedByes.toSet().map((t) => names[t]))}',
      if (repeatedPairs.isNotEmpty)
        'تعداد حریف متمایز کافی نیست. بازی تکراری در دور اول • ${listing(repeatedPairs.map((p) => "${names[p.first]} و ${names[p.last]}"))}',
      'این موارد را می‌پذیرید؟ برای تغییر تعداد حساب‌ها انصراف را بزنید.',
    ].join('\n\n');
  }

  int get cost =>
      repeatedByes.length * 1000000 +
      repeatedPairs.length * 10000 +
      loads.fold(0, (s, i) => s + i * i);
}

// An alternating path can move an existing bye between branches without
// changing branch sizes. Always augment at the lowest reachable team load.
List<Set<int>> _byes(List<Pair> groups, int n) {
  final picks = [for (final _ in groups) <int>{}];
  final loads = List.filled(n, 0);
  for (int start = 0; start < groups.length; start++) {
    final need = capacity(groups[start].length) - groups[start].length;
    for (int k = 0; k < need; k++) {
      final queue = [start], parent = <int, (int, int)>{};
      int best = -1, from = start;
      for (int i = 0; i < queue.length; i++) {
        final b = queue[i];
        for (final t in groups[b]) {
          if (picks[b].contains(t)) continue;
          if (best < 0 || loads[t] < loads[best]) {
            best = t;
            from = b;
          }
          if (loads[best] == 0) break;
          for (int j = 0; j < groups.length; j++) {
            if (!queue.contains(j) && picks[j].contains(t)) {
              parent[j] = (b, t);
              queue.add(j);
            }
          }
        }
        if (loads[best] == 0) break;
      }
      picks[from].add(best);
      loads[best]++;
      while (from != start) {
        final (prev, t) = parent[from]!;
        picks[from].remove(t);
        picks[prev].add(t);
        from = prev;
      }
    }
  }
  return picks;
}

// At most three opponents are forbidden per vertex. At eight or more
// remaining vertices the minimum degree guarantees a perfect matching.
List<Pair>? _pairs(Pair pool, Set<int> seen) {
  final result = <Pair>[];
  while (pool.length > 8) {
    final a = pool.removeLast();
    final i = pool.lastIndexWhere((b) => !seen.contains(_key(a, b)));
    result.add([a, pool.removeAt(i)]);
  }
  bool solve(Pair left) {
    if (left.isEmpty) return true;
    final a = left.first;
    for (int j = 1; j < left.length; j++) {
      if (seen.contains(_key(a, left[j]))) continue;
      result.add([a, left[j]]);
      if (solve(left.sublist(1)..removeAt(j - 1))) return true;
      result.removeLast();
    }
    return false;
  }

  return solve(pool) ? result : null;
}

Opening _candidate(List<int> counts, Random rng) {
  final k = counts.reduce(max);
  final teams = List.generate(counts.length, (i) => i)..shuffle(rng);
  final groups = List.generate(k, (_) => <int>[]);
  // Fill the least populated branches, randomizing equal loads.
  for (final t in teams) {
    final order = List.generate(k, (i) => i)..shuffle(rng);
    order.sort((a, b) => groups[a].length.compareTo(groups[b].length));
    for (final b in order.take(counts[t])) {
      groups[b].add(t);
    }
  }
  for (final g in groups) {
    g.shuffle(rng);
  }
  final byes = _byes(groups, counts.length);
  final seen = <int>{};
  final opening = List.generate(k, (_) => <Pair>[]);
  final order = List.generate(k, (i) => i)..shuffle(rng);
  int playable(int b) => groups[b].length - byes[b].length;
  order.sort((a, b) => playable(a).compareTo(playable(b)));
  for (final b in order) {
    final pool = groups[b].where((t) => !byes[b].contains(t)).toList();
    final matches = pool.length == 1
        ? [pool]
        : _pairs([...pool], seen) ??
              [for (int j = 0; j < pool.length; j += 2) pool.sublist(j, j + 2)];
    for (final p in matches) {
      if (p.length == 2) seen.add(_key(p.first, p.last));
    }
    opening[b] = [
      ...matches,
      for (final t in byes[b]) [t],
    ]..shuffle(rng);
  }
  return opening;
}

// Exact fallback for constrained draws. Allocate played seats first, then
// match the remaining account copies to first-round byes. Equal unused
// teams with identical opponents and memberships are interchangeable.
Opening? _exact(List<int> counts, int allowedRepeats, int limit, Random rng) {
  final k = counts.reduce(max), total = counts.reduce((a, b) => a + b);
  final sizes = [
    for (int b = 0; b < k; b++) total ~/ k + (b < total % k ? 1 : 0),
  ];
  sizes.sort((a, b) => (2 * a - capacity(a)).compareTo(2 * b - capacity(b)));
  final byes = [for (final s in sizes) capacity(s) - s];
  final played = [for (int b = 0; b < k; b++) sizes[b] - byes[b]];
  final totalByes = byes.reduce((a, b) => a + b);
  final maySkip = counts.length - totalByes + limit;
  final byeMask = [
    for (int i = 0; i < k; i++)
      if (byes[i] > 0) 1 << i,
  ];
  final result = List.generate(k, (_) => <Pair>[]);
  final left = [...counts], masks = List.filled(counts.length, 0);
  final seen = <int, int>{};
  final order = List.generate(counts.length, (i) => i)..shuffle(rng);
  order.sort((a, b) => counts[b].compareTo(counts[a]));

  // Once only full, equal-sized branches remain, any residual membership
  // fits by balancing the loads. Solve for bye recipients first instead of
  // enumerating subsets of a large power-of-two bracket.
  bool complete(int fullStart) {
    final chosen = List.generate(k, (_) => <int>{});
    bool place(int t, Set<int> visited) {
      for (int b = 0; b < k; b++) {
        if (masks[t] & (1 << b) != 0 ||
            chosen[b].contains(t) ||
            !visited.add(b)) {
          continue;
        }
        if (chosen[b].length < byes[b]) {
          chosen[b].add(t);
          return true;
        }
        for (final prior in chosen[b].toList()) {
          if (place(prior, visited)) {
            chosen[b]
              ..remove(prior)
              ..add(t);
            return true;
          }
        }
      }
      return false;
    }

    final fullCount = k - fullStart;
    final loads = List.filled(counts.length, 0);
    int missing = totalByes;
    for (final t in order) {
      while (left[t] - loads[t] > fullCount) {
        if (!place(t, {})) return false;
        loads[t]++;
        missing--;
      }
    }
    for (int level = 0; level < k && missing > 0; level++) {
      for (final t in order) {
        if (missing == 0) break;
        if (loads[t] == level && left[t] > level && place(t, {})) {
          loads[t]++;
          missing--;
        }
      }
    }
    if (missing != 0 || totalByes - loads.where((v) => v > 0).length > limit) {
      return false;
    }
    for (int b = 0; b < fullStart; b++) {
      result[b].addAll(chosen[b].map((t) => [t]));
      result[b].shuffle(rng);
    }
    final pools = List.generate(fullCount, (_) => <int>[]);
    for (final t in order) {
      pools.sort((a, b) => a.length.compareTo(b.length));
      for (final group in pools.take(left[t] - loads[t])) {
        group.add(t);
      }
    }
    final used = seen.keys.toSet();
    for (final (i, group) in pools.indexed) {
      final pairs = _pairs(group..shuffle(rng), used)!;
      result[fullStart + i] = pairs;
      used.addAll(pairs.map((p) => _key(p.first, p.last)));
    }
    return true;
  }

  bool fill(int b, Pair chosen, int repeats) {
    int unavoidable = 0, exhausted = 0;
    for (final t in order) {
      final remaining = k - b - (masks[t] & (1 << b) != 0 ? 1 : 0);
      if (left[t] == 0) exhausted++;
      final available = byeMask
          .where((bit) => masks[t] & bit == 0 && bit < (1 << b))
          .length;
      if (left[t] > remaining + available) return false;
      unavoidable += max(0, left[t] - remaining - 1);
    }
    if (unavoidable > limit || exhausted > maySkip) return false;
    if (b == k || played[b] >= 8 && byes.skip(b).every((n) => n == 0)) {
      return complete(b);
    }
    if (chosen.length == played[b]) {
      if (played[b] >= 8) {
        final pairs = _pairs([...chosen], seen.keys.toSet())!;
        result[b] = pairs;
        for (final pair in pairs) {
          seen[_key(pair.first, pair.last)] = 1;
        }
        if (fill(b + 1, [], repeats)) return true;
        for (final pair in pairs) {
          seen.remove(_key(pair.first, pair.last));
        }
        return false;
      }
      result[b] = [
        for (int i = 0; i < chosen.length; i += 2)
          chosen.sublist(i, min(i + 2, chosen.length)),
      ];
      return fill(b + 1, [], repeats);
    }
    final equivalent = <String>{};
    for (final t in order) {
      if (left[t] == 0 ||
          masks[t] & (1 << b) != 0 ||
          exhausted == maySkip && left[t] == 1) {
        continue;
      }
      if (played[b] >= 8 &&
          chosen.isNotEmpty &&
          order.indexOf(t) < order.indexOf(chosen.last)) {
        continue;
      }
      final key = played[b] < 8 && chosen.length.isOdd
          ? _key(chosen.last, t)
          : null;
      final extra = seen.containsKey(key) ? 1 : 0;
      if (repeats + extra > allowedRepeats) continue;
      final neighbors = [
        for (int i = 0; i < counts.length; i++)
          if (seen.containsKey(_key(i, t))) i,
      ];
      if (!equivalent.add('${left[t]}/${masks[t]}/$neighbors')) continue;
      if (key != null) seen[key] = (seen[key] ?? 0) + 1;
      masks[t] |= 1 << b;
      left[t]--;
      if (fill(b, [...chosen, t], repeats + extra)) return true;
      left[t]++;
      masks[t] ^= 1 << b;
      if (key != null) {
        if (seen[key] == 1) {
          seen.remove(key);
        } else {
          seen[key] = seen[key]! - 1;
        }
      }
    }
    return false;
  }

  return fill(0, [], 0) ? result : null;
}

const accountChoices = [1, 2, 4];
DrawPlan planDraw(List<int> counts, int seed) {
  check(counts.every(accountChoices.contains), 'تعداد حساب مجاز ۱، ۲ یا ۴ است');
  return historicalDraw(counts, seed);
}

// Keep the v1.0.3 allocator stable for backups that included three accounts.
DrawPlan historicalDraw(List<int> counts, int seed) {
  check(
    counts.length >= 2 &&
        counts.length <= 1024 &&
        counts.every((x) => x >= 1 && x <= 4),
  );
  final rng = Random(seed);
  DrawPlan? best;
  final k = counts.reduce(max), total = counts.reduce((a, b) => a + b);
  // Among the j branches with the fewest played seats, each team must place
  // at least count - (k-j) accounts. Only one bye per team is repeat-free.
  final seats = [
    for (int b = 0; b < k; b++) total ~/ k + (b < total % k ? 1 : 0),
  ].map((n) => 2 * n - capacity(n)).toList()..sort();
  int minByes = 0, slots = 0;
  for (int j = 1; j <= k; j++) {
    slots += seats[j - 1];
    final need = counts.fold<int>(0, (s, n) => s + max(0, n - (k - j) - 1));
    minByes = max(minByes, need - slots);
  }
  final small = total <= 4 * k;
  for (int i = 0; i < (small ? 1 : 64); i++) {
    final p = DrawPlan(_candidate(counts, rng), counts.length);
    if (best == null || p.cost < best.cost) best = p;
    final low = [
      for (final (t, v) in p.loads.indexed)
        if (v < counts[t]) v,
    ].reduce(min);
    if (p.repeatedPairs.isEmpty &&
        p.repeatedByes.length == minByes &&
        p.loads.reduce(max) <= low + 1) {
      break;
    }
  }
  final fallback = best!;
  final improve = fallback.repeatedByes.length > minByes;
  for (
    int limit = 0;
    limit < (improve ? k * 2 + 1 : fallback.repeatedPairs.length);
    limit++
  ) {
    final result = _exact(counts, limit, minByes, rng);
    if (result != null) return DrawPlan(result, counts.length);
  }
  return fallback;
}
