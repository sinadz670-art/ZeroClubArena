import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:arena/core/database/store.dart';
import 'package:arena/engines/game.dart';
import 'package:arena/engines/tournament.dart';
import 'package:arena/engines/results.dart';
import 'package:arena/features/bracket.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'organizer_test.dart' show options, league;
import 'rules_test.dart' show game, act;
import 'storage_test.dart' show cmd, config, change;

Json mixed(List<int> counts) => {
  ...options(counts.reduce(max), n: counts.length),
  'counts': counts,
};
Future<Json> readMatch(Store db) async => jsonDecode(
  (await db.one('SELECT state FROM matches WHERE id=?', 'm'))['state'],
);
Future<void> action(
  Store db,
  String op,
  int side, {
  int value = 0,
  String card = '',
  int now = 1500,
}) async {
  final rev = (await db.one(
    'SELECT revision FROM matches WHERE id=?',
    'm',
  ))['revision'];
  await db.apply({
    ...cmd('m', op),
    'side': side,
    'rev': rev,
    'value': value,
    'card': card,
    'time': now,
  });
}

Future<void> fund(Store db, int rounds) async {
  for (int i = 0; i < rounds; i++) {
    final s = await readMatch(db);
    await action(db, 'raise', s.proposer, value: 2);
    await action(db, 'raise', s.holder, value: 4);
    await action(db, 'reject', 1 - s.holder);
  }
}

void main() {
  test('2 to 128 complete fixed routes and first round byes only', () {
    for (int n = 2; n <= 128; n++) {
      final size = capacity(n);
      final c = Cup.create(options(1, n: n));
      expect(c.games.length, size - 1);
      expect(c.games.where((g) => g['p'].length == 1), hasLength(size - n));
      final ids = [for (final g in c.games) (g['id'], g['next'], g['slot'])];
      for (final g in c.games) {
        if (g['r'] > 1) {
          expect(g['p'].length, 2);
        }
        if (g['win'] == null) {
          expect(c.ready(g), true);
          c.finish(g['id'], 0, []);
        }
        if (g['next'] != null) {
          expect(c.games[g['next']]['p'][g['slot']], g['win']);
        }
      }
      expect(c.data['champ'], isNotNull);
      expect(ids, [for (final g in c.games) (g['id'], g['next'], g['slot'])]);
      for (int k = 2; k <= 4; k++) {
        final plan = historicalDraw(List.filled(n, k), n * 10 + k);
        expect(plan.repeatedByes.length, max(0, (size - n) * k - n));
        if (n >= 5) {
          expect(plan.repeatedPairs, isEmpty, reason: 'n=$n k=$k');
        }
        expect(
          plan.loads.reduce(max) - plan.loads.reduce(min),
          lessThanOrEqualTo(1),
        );
      }
    }
  });
  test('balanced allocation and real team fees', () {
    final rng = Random(37);
    for (final counts in [
      [4, 2, 2, 2],
      [4, 1],
      [4, 1, 1, 1, 1],
      for (int n = 2; n <= 128; n++)
        List.generate(n, (_) => 1 + rng.nextInt(4)),
    ]) {
      final plan = historicalDraw(counts, 7);
      expect(historicalDraw(counts, 7).groups, plan.groups);
      final totals = List.filled(counts.length, 0), sizes = <int>[];
      for (final g in plan.groups) {
        final all = g.expand((p) => p).toList();
        expect(all.toSet().length, all.length);
        sizes.add(all.length);
        for (final t in all) {
          totals[t]++;
        }
      }
      expect(sizes.reduce(max) - sizes.reduce(min), lessThanOrEqualTo(1));
      expect(totals, counts);
    }
    final c = Cup.create(mixed([4, 2, 2, 2]));
    expect(c.lives, 4);
    expect(c.data['money']['entries'], 10);
    expect(c.data['money']['total'], 2000000);
    while (c.data['champ'] == null) {
      final g = c.games.firstWhere((g) => c.ready(g) && g['win'] == null);
      c.finish(g['id'], 0, []);
    }
    expect(c.data['survivors'], hasLength(4));
  });
  test('relaxations and automatic qualifications require approval', () {
    for (final counts in [
      [2, 2],
      [2, 2, 2, 2, 2],
      [4, 1],
    ]) {
      final cfg = mixed(counts)..remove('approved');
      expect(() => Cup.create(cfg), throwsStateError);
      expect(historicalDraw(counts, 42).warning, true);
      final c = Cup.create({...cfg, 'approved': true});
      if (counts.last == 1) {
        expect(c.games.where((g) => g['autoQualify'] == true), hasLength(3));
      }
    }
    expect(historicalDraw([4, 2, 1, 3], 42).warning, false);
    final boundary = historicalDraw([
      1,
      1,
      3,
      3,
      2,
      3,
      4,
      2,
      2,
      4,
      2,
      3,
      3,
      1,
      2,
      2,
      3,
      3,
      3,
      3,
      2,
      2,
      2,
      3,
      4,
      2,
      3,
      3,
      1,
      2,
      2,
      4,
      1,
      4,
      2,
      3,
      4,
      4,
      1,
      4,
      3,
      3,
      2,
      2,
      3,
      4,
      4,
      1,
      3,
      2,
    ], 4);
    expect(boundary.repeatedByes, hasLength(12));
    expect(boundary.repeatedPairs, isEmpty);
    expect(
      boundary.groups.map((g) => g.expand((p) => p).length).toList()..sort(),
      [32, 32, 33, 33],
    );
    final tight = historicalDraw([1, 1, 1, 2, 2, 2, 2, 2, 3, 3, 3, 4, 4, 4], 4);
    expect(tight.warning, false);
    final forced = historicalDraw([1, 1, 1, 1, 2, 2, 2, 2, 2, 4, 4, 4, 4, 4], 4);
    expect(forced.repeatedByes, hasLength(1));
    expect(forced.repeatedPairs, isEmpty);
    expect(() => historicalDraw([0, 2], 8), throwsStateError);
    expect(() => historicalDraw([5, 2], 8), throwsStateError);
  });
  test(
    'immediate advancement, stable positions and minimal correction path',
    () {
      var c = Cup.create(options(1, n: 8));
      final t = Tree(c, {});
      final first = c.games[0], next = first['next'];
      c = register(c, 0, 0, []).cup;
      expect(t.refresh(c), true);
      expect(c.games[next]['p'], [first['p'][0], null]);
      expect(t.at(t.rects[next]!.center), isNull);
      expect(() => register(c, next, 0, []), throwsStateError);
      c = register(c, 1, 1, []).cup;
      expect(t.refresh(c), true);
      expect(t.at(t.rects[next]!.center), next);
      expect(c.games[3]['win'], isNull);
      c = register(c, next, 0, [11, 4]).cup;
      c = register(c, 2, 0, []).cup;
      expect(register(c, 2, 1, []).invalidated, 0);
      c = register(c, 3, 1, []).cup;
      c = register(c, 5, 0, [11, 8]).cup;
      c = register(c, 6, 0, []).cup;
      final edit = register(c, 0, 1, []);
      expect(edit.affected.map((g) => g['id']), [4, 6]);
      expect(edit.invalidated, 2);
      expect(edit.cup.games[5], c.games[5]);
      expect(edit.cup.games[6]['p'], [null, c.games[5]['win']]);
      expect(edit.cup.data['champ'], isNull);
      expect(Tree(edit.cup, {}).rects, t.rects);
    },
  );
  test(
    'correction before qualification retains unrelated league scores on re-entry',
    () {
      var c = league();
      final keep = c.finals
          .where((g) => (g['p'] as List).every((e) => (e as int) >= c.n))
          .toList();
      final first = c.games.firstWhere(
        (g) => g['b'] == 0 && g['r'] == 1 && g['p'].length == 2,
      );
      c = register(
        c,
        first['id'],
        first['p'][0] == first['win'] ? 1 : 0,
        [],
      ).cup;
      expect(c.data['heldLeague'], keep);
      expect(c.data['champ'], isNull);
      while (c.data['survivors'] == null) {
        final g = c.games.firstWhere((g) => c.ready(g) && g['win'] == null);
        final side = c.team(g['p'][0]) == 0 || c.team(g['p'][0]) == 4 ? 0 : 1;
        c = register(c, g['id'], side, []).cup;
      }
      expect(c.data['heldLeague'], isNull);
      for (final g in keep) {
        expect(c.games[g['id']], g);
      }
    },
  );
  test('league correction preserves games between other qualifiers', () {
    final c = league();
    final fixture = c.finals.first;
    final changed = register(c, fixture['id'], 1, []);
    for (final old in c.finals.skip(1)) {
      expect(changed.cup.games[old['id']], old);
    }
  });
  test(
    'redraw approval, normalized accounts, locks, audit and replay',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      await db.apply(cmd('c', 'cup', {'config': options(1, n: 4)}));
      Json redraw(int rev, bool ok) => cmd('c', 'redraw', {
        'revision': rev,
        'confirm': ok,
        'counts': [4, 2, 2, 2],
        'seed': 42,
        'approved': true,
      });
      await expectLater(db.apply(redraw(0, false)), throwsStateError);
      await db.apply(redraw(0, true));
      expect(await db.rows('SELECT * FROM accounts'), hasLength(10));
      final c = Cup(
        jsonDecode(
          (await db.one('SELECT state FROM cups WHERE id=?', 'c'))['state'],
        ),
      );
      final g = c.games.firstWhere((g) => c.ready(g));
      await db.apply(
        cmd('c', 'result', {
          'game': g['id'],
          'side': 0,
          'revision': 1,
          'scores': [],
        }),
      );
      await expectLater(db.apply(redraw(2, true)), throwsStateError);
      await db.apply(
        cmd('c', 'result', {
          'game': g['id'],
          'side': 1,
          'revision': 2,
          'scores': [],
          'confirm': true,
        }),
      );
      expect(
        (await db.history('c')).where((e) => e['kind'] == 'result'),
        hasLength(2),
      );
      final original = await db.rows('SELECT * FROM cups');
      await db.restore(await db.backup());
      expect(await db.rows('SELECT * FROM cups'), original);
      expect(await db.rows('PRAGMA foreign_key_check'), isEmpty);
    },
  );
  test(
    'pre-update journal preserves the original draw and active timer',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      final cfg = options(2)..remove('approved');
      final raw = jsonEncode({
        'schema': 2,
        'created': '2026-12-24',
        'commands': [
          cmd('c', 'cup', {'config': cfg}),
          cmd('m', 'new', {'config': config}),
          cmd('m', 'hand', {'rev': 2, 'side': 0, 'handRules': 2}),
        ],
      });
      await db.restore(
        jsonEncode({
          'data': raw,
          'sha256': sha256.convert(utf8.encode(raw)).toString(),
        }),
      );
      expect(
        jsonDecode(
          (await db.one('SELECT state FROM cups WHERE id=?', 'c'))['state'],
        ),
        Cup.create(cfg, legacy: true).data,
      );
      expect((await readMatch(db)).elapsedAt(6000), 5000);
      await change(db, 'm', 'hand');
      expect((await readMatch(db)).elapsedAt(6000), 0);
    },
  );
  test('token cap is per side and never blocks legal proposals', () {
    for (final start in [6, 8, 9, 10]) {
      final s = game(true, 21)..['tokens'] = [3, start];
      expect(s.canRaise(1, 2), true);
      expect(act(s, 'raise', 1, 2)['tokens'], [3, min(10, start + 2)]);
    }
  });
  for (final card in lasting) {
    test(
      'persistent $card survives hands, optional late counter and cleanup',
      () {
        var s = game(true, 21)..['tokens'] = [10, 0];
        s = act(act(s, 'use', 0, 0, card), 'resolve');
        s = act(s, 'hand', 1);
        expect(s.effects.single['card'], card);
        final id = s.effects.single['id'];
        expect(() => act(s, 'dispel', 1, id), throwsStateError);
        s['tokens'][1] = 10;
        expect(() => act(s, 'dispel', 0, id), throwsStateError);
        final found = act(s, 'dispel', 1, id);
        expect(found['tokens'], [10 - prices[card]!, 9 - prices[card]!]);
        expect(found.effects, isEmpty);
        expect(() => act(found, 'dispel', 1, id), throwsStateError);
        expect(act(s, 'abandon').effects, isEmpty);
        final last = act(s, 'correct', 1, 20);
        expect(act(last, 'hand', 1).effects, isEmpty);
        final duel = act(last, 'hand');
        expect(act(duel, 'dispel', 1, id).effects, isEmpty);
      },
    );
  }
  test(
    'two instances, actual token earnings, reopen, undo, redo and backup',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      final file = File('${dir.path}/arena.db');
      var db = Store(NativeDatabase(file));
      addTearDown(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
      await db.apply(
        cmd('m', 'new', {
          'config': {...config, 'target': 21, 'shah': true},
        }),
      );
      await fund(db, 6);
      expect((await readMatch(db))['tokens'], [10, 10]);
      expect((await db.rows('SELECT * FROM tokens WHERE delta=0')).length, 2);
      await action(db, 'use', 1, card: 'خالی بازی');
      await action(db, 'resolve', 1);
      await fund(db, 1);
      expect(await db.rows('SELECT * FROM tokens WHERE delta=1'), hasLength(1));
      for (int i = 0; i < 2; i++) {
        await action(db, 'use', 0, card: 'صندوقی');
        await action(db, 'resolve', 0);
      }
      await change(db, 'm', 'hand');
      await db.close();
      db = Store(NativeDatabase(file));
      final before = await readMatch(db);
      expect(before.effects, hasLength(2));
      await action(db, 'dispel', 1, value: 2, card: 'صندوقی');
      final after = await readMatch(db);
      expect(after['tokens'], [4, 6]);
      expect(after.effects.single['id'], 1);
      await expectLater(action(db, 'dispel', 1, value: 2), throwsStateError);
      await change(db, 'm', 'undo');
      expect(await readMatch(db), before);
      await change(db, 'm', 'redo');
      expect(await readMatch(db), after);
      await db.restore(await db.backup());
      expect(await readMatch(db), after);
    },
  );
  test('timer resets after hands only, paused at zero', () {
    for (final shah in [true, false]) {
      final s = act(game(shah), 'start');
      expect(act(s, 'replay').elapsedAt(5123), 5000);
      final usingCard = shah
          ? act(s, 'raise', 1, 2)
          : act(s, 'use', 0, 0, 'آنتن');
      expect(usingCard.elapsedAt(5123), 5000);
      for (final ended in [
        act(s, 'hand'),
        act(s, 'hand', 1),
        shah ? act(usingCard, 'reject') : act(s, 'blank', 1),
      ]) {
        expect(ended['since'], isNull);
        expect(ended.elapsedAt(11234), 0);
        expect(act(ended, 'start').elapsedAt(1123), 1000);
      }
    }
  });
  test(
    'timer history restores paused values across hand, undo, redo and recovery',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      await db.apply(cmd('m', 'new', {'config': config}));
      await action(db, 'pause', 0, now: 7600);
      await action(db, 'hand', 1, now: 8200);
      await change(db, 'm', 'undo');
      expect((await readMatch(db)).elapsedAt(9200), 6600);
      await change(db, 'm', 'redo');
      await db.restore(await db.backup());
      expect((await readMatch(db)).elapsedAt(10000), 0);
    },
  );
}
