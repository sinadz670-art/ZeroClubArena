import 'dart:io';
import 'dart:math';
import 'package:arena/engines/tournament.dart';
import 'package:arena/engines/results.dart';

void main() {
  verifyAllocations();
  verifyGames();
}

void verifyAllocations() {
  final r = Random(41);
  int cases = 0, byes = 0, pairs = 0;
  final sw = Stopwatch()..start();
  void verify(List<int> counts) {
    final plan = planDraw(counts, 4);
    final sums = List.filled(counts.length, 0);
    final sizes = <int>[];
    for (final group in plan.groups) {
      final teams = group.expand((p) => p).toList();
      if (teams.length != teams.toSet().length) throw 'duplicate';
      sizes.add(teams.length);
      for (final t in teams) {
        sums[t]++;
      }
      if (teams.length > 1 &&
          group.where((p) => p.length == 1).length !=
              capacity(teams.length) - teams.length) {
        throw 'bye';
      }
    }
    if (sums.toString() != counts.toString() ||
        sizes.reduce(max) - sizes.reduce(min) > 1) {
      throw 'wrong allocation';
    }
    if (plan.repeatedByes.isNotEmpty) byes++;
    if (plan.repeatedPairs.isNotEmpty) pairs++;
    cases++;
  }

  for (int n = 2; n <= 14; n++) {
    for (int a = 0; a <= n; a++) {
      for (int b = 0; b <= n - a; b++) {
        verify([
          ...List.filled(a, 1),
          ...List.filled(b, 2),

          ...List.filled(n - a - b, 4),
        ]);
      }
    }
  }
  stdout.writeln(
    '$cases complete. $byes bye conflicts, $pairs pair conflicts. ${sw.elapsedMilliseconds} ms',
  );
  for (int n = 15; n <= 128; n++) {
    for (int j = 0; j < 6; j++) {
      verify(List.generate(n, (_) => [1, 2, 4][r.nextInt(3)]));
    }
  }
  stdout.writeln(
    '$cases complete. $byes bye conflicts, $pairs pair conflicts. ${sw.elapsedMilliseconds} ms',
  );
}

void verifyGames() {
  final random = Random(112);
  int cases = 0;
  for (int n = 2; n <= 128; n++) {
    final cfg = {
      'counts': List.generate(n, (i) => [1, 2, 4][random.nextInt(3)]),
      'seed': n,
      'names': List.generate(n, (i) => 't$i'),
      'approved': true,
      'fee': 1000,
      'percent': 10,
    };
    var c = Cup.create(cfg);
    for (int j = 0; j < 5; j++) {
      while (c.data['champ'] == null) {
        final g = c.games.firstWhere((g) => g['win'] == null && c.ready(g));
        c.finish(g['id'], random.nextInt(g['p'].length), []);
      }
      for (final g in c.games) {
        if (g['win'] == null ||
            !g['p'].contains(g['win']) ||
            g['p'].contains(null) ||
            g['next'] != null &&
                c.games[g['next']]['p'][g['slot']] != g['win']) {
          throw 'invalid $n';
        }
      }
      final eligible = c.games.where((g) => c.ready(g)).toList()
        ..shuffle(random);
      final g = eligible.first;
      c = register(c, g['id'], g['p'][0] == g['win'] ? 1 : 0, []).cup;
      cases++;
    }
  }
  stdout.writeln('completed and corrected $cases brackets');
}
