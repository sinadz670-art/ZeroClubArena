typedef Json = Map<String, dynamic>;
void check(bool condition, [String message = 'حرکت غیرمجاز']) {
  if (!condition) throw StateError(message);
}

class Duel {
  final int count, limit;
  final List<int> hits, turns, eligible;
  int current = 0;
  int? winner;
  bool sudden = false;
  Duel(this.count, this.limit)
    : hits = List.filled(count, 0),
      turns = List.filled(count, 0),
      eligible = List.generate(count, (i) => i) {
    check(count >= 2 && count <= 4 && limit > 0);
  }
  factory Duel.read(Json s) {
    final d = Duel(s['names'].length, s['players']);
    for (final hit in s['attempts']) {
      d.play(d.current, hit);
    }
    return d;
  }
  int remaining(int i) => eligible.contains(i) && winner == null
      ? (sudden ? turns[eligible.last] + 1 : limit) - turns[i]
      : 0;
  void play(int player, bool hit) {
    check(winner == null && player == current);
    turns[player]++;
    if (hit) hits[player]++;
    if (!sudden && count == 2) {
      for (int i = 0; i < 2; i++) {
        if (hits[i] > hits[1 - i] + remaining(1 - i)) {
          winner = i;
          return;
        }
      }
    }
    final next = eligible.indexOf(player) + 1;
    if (next < eligible.length) {
      current = eligible[next];
      return;
    }
    if (turns[player] >= limit) {
      final best = eligible.map((i) => hits[i]).reduce((a, b) => a > b ? a : b);
      eligible.removeWhere((i) => hits[i] < best);
      if (eligible.length == 1) {
        winner = eligible.first;
        return;
      }
      sudden = true;
    }
    current = eligible.first;
  }
}
