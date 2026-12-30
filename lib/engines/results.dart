import 'game.dart';
import 'tournament.dart';

/// A stable identity across renumbering when another branch is corrected.
String fixtureKey(Json game) =>
    "${game['b']}/${game['r']}/${game['duel']}/${game['p'].join(',')}";

class ResultChange {
  final Cup cup;
  final int invalidated;
  final bool rebuilt;
  final List<Json> affected;
  ResultChange(
    this.cup,
    this.invalidated,
    this.rebuilt, [
    this.affected = const [],
  ]);
}

ResultChange register(Cup current, int index, int side, List scores) {
  final c = Cup(copy(current.data));
  check(index >= 0 && index < c.games.length);
  final Json game = c.games[index];
  final List seats = game['p'];
  check(c.ready(game) && seats.length > 1 && side >= 0 && side < seats.length);
  check(
    scores.isEmpty ||
        scores.length == seats.length &&
            scores.every((n) => n is int && n >= 0 && n <= 999999),
    'امتیازها را کامل وارد کنید یا همه را خالی بگذارید',
  );
  final int branch = game['b'];
  final old = game['win'];
  final changed = old != null && old != seats[side];
  if (c.fixed) {
    return _fixedResult(c, game, side, scores, changed);
  }
  final invalid = <String, Json>{};
  if (changed) {
    // Keep parallel branches and independent league fixtures. Replay later
    // fixtures only when the same accounts meet in the same round.
    c.data.remove('champ');
    final int round = game['r'];
    if (branch >= 0) {
      for (final field in ['survivors', 'format', 'alive']) {
        c.data.remove(field);
      }
    }
    c.games.removeWhere((g) {
      final drop = branch >= 0
          ? g['b'] == -1 || g['b'] == branch && g['r'] > round
          : g['b'] == -1 && g['r'] > round;
      if (drop && g['p'].length > 1 && g['win'] != null) {
        invalid[fixtureKey(g)] = g;
      }
      return drop;
    });
    for (int i = 0; i < c.games.length; i++) {
      c.games[i]['id'] = i;
    }
    game['win'] = null;
  }
  if (game['win'] == null) {
    c.finish(game['id'], side, scores);
  } else {
    game['scores'] = scores;
  }
  if (changed) {
    for (int i = 0; i < c.games.length; i++) {
      final Json next = c.games[i];
      if (next['win'] != null) continue;
      final previous = invalid[fixtureKey(next)];
      if (previous == null) continue;
      // A changed qualifier or life distribution invalidates the finals.
      if (next['b'] == -1 && branch >= 0) continue;
      if (next['b'] == -1 && next['duel']) continue;
      invalid.remove(fixtureKey(next));
      c.finish(i, next['p'].indexOf(previous['win']), previous['scores'] ?? []);
    }
  }
  c.data['revision'] = (current.data['revision'] ?? 0) + 1;
  return ResultChange(c, invalid.length, changed, invalid.values.toList());
}

ResultChange _fixedResult(
  Cup c,
  Json game,
  int side,
  List scores,
  bool changed,
) {
  final affected = <Json>[];
  final previousFinals = <Json>[];
  final league = c.data['format'] == 'لیگ';
  final int branch = game['b'];
  if (changed) {
    c.data.remove('champ');
    if (branch >= 0) {
      // Reserve independent league scores while a qualifier is undecided.
      final List held = c.data['heldLeague'] ?? [];
      held.removeWhere((g) {
        if (!g['p'].any((e) => e ~/ c.n == branch)) return false;
        affected.add(g);
        return true;
      });
      // Only the winner's route loses its old input. The other slot stays put.
      Json child = game;
      while (child['next'] != null) {
        final Json parent = c.games[child['next']];
        affected.add(copy(parent));
        parent['p'][child['slot']] = null;
        if (parent['win'] == null) break;
        parent['win'] = null;
        parent.remove('scores');
        child = parent;
      }
      for (final key in ['format', 'alive', 'survivors']) {
        c.data.remove(key);
      }
    }
    c.games.removeWhere((g) {
      final remove = g['b'] == -1 && (branch >= 0 || g['r'] > game['r']);
      if (remove) previousFinals.add(g);
      return remove;
    });
    game['win'] = null;
  }
  if (game['win'] == null) {
    c.finish(game['id'], side, scores);
  } else {
    game['scores'] = scores;
  }
  // Reuse a championship result only when the exact same accounts still
  // occupy that fixture, including any newly determined league tie.
  for (int i = 0; i < c.games.length && previousFinals.isNotEmpty; i++) {
    final Json g = c.games[i];
    if (g['b'] != -1 || g['win'] != null) continue;
    final old = previousFinals.indexWhere(
      (p) => fixtureKey(p) == fixtureKey(g),
    );
    if (old < 0) continue;
    final previous = previousFinals.removeAt(old);
    if (previous['win'] != null) {
      c.finish(i, g['p'].indexOf(previous['win']), previous['scores'] ?? []);
    }
  }
  for (final g in previousFinals) {
    if (league &&
        branch >= 0 &&
        c.data['survivors'] == null &&
        g['r'] == 1 &&
        g['p'].every((e) => e ~/ c.n != branch)) {
      if (g['win'] != null) (c.data['heldLeague'] ??= []).add(g);
    } else {
      affected.add(g);
    }
  }
  c.data['revision'] = (c.data['revision'] ?? 0) + 1;
  return ResultChange(
    c,
    affected.where((g) => g['win'] != null).length,
    changed,
    affected,
  );
}
