import 'package:flutter_test/flutter_test.dart';
import 'package:arena/engines/tournament.dart';

Cup finalStage(List<int> teams) => Cup({
  'names': ['a', 'b', 'c', 'd'],
  'survivors': [for (int i = 0; i < teams.length; i++) teams[i] + i * 4],
  'games': [],
})..stage();
void main() {
  test('legacy ring constraints 2–128 x 1–4 and deterministic seeds', () {
    for (int n = 2; n <= 128; n++) {
      for (int k = 1; k <= 4; k++) {
        if (k > n - (n.isEven ? 1 : 0)) {
          expect(() => legacyDraw(n, k, 42), throwsStateError);
          continue;
        }
        final seed = n * 409 + k;
        final x = legacyDraw(n, k, seed);
        expect(x, legacyDraw(n, k, seed));
        final seen = <String>{};
        for (final matches in x) {
          expect(matches.expand((a) => a).toSet().length, n);
          expect(matches.where((p) => p.length == 1).length, n % 2);
          for (final p in matches) {
            expect(seen.add((p..sort()).join('-')), true);
          }
        }
      }
    }
  });
  test('progressive elimination, odd byes and same team direct champion', () {
    for (int n = 5; n <= 32; n++) {
      final c = Cup.create({
        'names': List.generate(n, (i) => 'T$i'),
        'fee': 0,
        'percent': 10,
        'seed': 19,
        'approved': true,
        'lives': 4,
      });
      while (c.data['champ'] == null) {
        final g = c.games.firstWhere((x) => x['win'] == null);
        c.finish(
          g['id'],
          g['p'].indexWhere((e) => c.team(e) == 0) == 1 ? 1 : 0,
          [1, 0],
        );
      }
      expect(c.data['champ'], 0);
      expect(c.finals, isEmpty);
      expect(c.games.where((g) => g['p'].length == 2).length, 4 * (n - 1));
    }
  });
  test('asymmetric and mixed lives', () {
    for (final ids in [
      [0, 0, 1],
      [0, 0, 1, 1],
      [0, 0, 0, 1],
      [0, 0, 1, 2],
    ]) {
      final c = finalStage(ids);
      int losses = 0;
      while (c.data['champ'] == null) {
        final g = c.games.last;
        expect(c.team(g['p'][0]), isNot(c.team(g['p'][1])));
        c.finish(g['id'], c.team(g['p'][0]) == 1 ? 0 : 1, [1, 0]);
        losses++;
      }
      expect(c.data['champ'], 1);
      expect(losses, ids.where((e) => e != 1).length);
    }
  });
  test('league ties and outright win', () {
    final c = finalStage([0, 1, 2]);
    for (int i = 0; i < 3; i++) {
      c.finish(i, i == 1 ? 1 : 0, [1, 0]);
    }
    expect(c.games.last['duel'], true);
    c.finish(3, 2, [1, 1, 2]);
    expect(c.data['champ'], 2);
    for (final n in [3, 4]) {
      final c = finalStage(List.generate(n, (i) => i));
      expect(c.games.length, n * (n - 1) ~/ 2);
      for (int i = 0; i < c.games.length; i++) {
        c.finish(i, 0, [1, 0]);
      }
      expect(c.data['champ'], 0);
    }
  });
  test('a four-team league sends only the tied leaders to the duel', () {
    final c = finalStage([0, 1, 2, 3]);
    // A beats B and C, B beats C and D, D beats A and C.
    const wins = [0, 0, 1, 0, 0, 1];
    for (int i = 0; i < wins.length; i++) {
      c.finish(i, wins[i], [2, 0]);
    }
    final g = c.games.last;
    expect(g['duel'], isTrue);
    expect([for (final a in g['p']) c.team(a)], [0, 1, 3]);
    c.finish(6, 2, [0, 0, 1]);
    expect(c.data['champ'], 3);
  });
  test('legacy odd later rounds prefer the entries with fewer prior byes', () {
    for (int seed = 1; seed <= 80; seed++) {
      final c = Cup.create({
        'names': ['a', 'b', 'c', 'd', 'e'],
        'fee': 0,
        'percent': 0,
        'seed': seed,
        'lives': 1,
      }, legacy: true);
      final first = c.games.singleWhere((a) => a['p'].length == 1)['win'];
      for (final g in c.games.take(3).toList()) {
        if (g['win'] == null) c.finish(g['id'], 0, [2, 1]);
      }
      final second = c.games.singleWhere(
        (a) => a['r'] == 2 && a['p'].length == 1,
      )['win'];
      expect(first, isNot(second));
    }
  });
  test('toman once per team', () {
    final m = finances(16, 2, 500000, 20);
    expect(
      [m['entries'], m['total'], m['cut'], m['prize']],
      [32, 8000000, 1600000, 6400000],
    );
    expect(finances(4, 3, 0, 100)['prize'], 0);
  });
}
