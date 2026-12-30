import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:arena/core/ui.dart';
import 'package:arena/core/database/store.dart';
import 'package:arena/features/bracket.dart';
import 'package:arena/features/social.dart';
import 'package:arena/engines/results.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'storage_test.dart' show config, cmd, change;

Json options(int lives, {int n = 5, String title = 'جام زمستان زیرو کلاب'}) => {
  ...config,
  'target': 11,
  'date': '۱۴۰۵/۱۰/۰۲',
  'title': title,
  'seed': 42,
  'approved': true,
  'names': List.generate(
    n,
    (i) => i < 6
        ? ['آذر', 'شاهین', 'کارون', 'ستاره', 'عقاب', 'پارس'][i]
        : 'تیم $i',
  ),
  'lives': lives,
  'rosters': {
    'آذر': ['علی'],
  },
  'fee': 500000,
  'percent': 15,
};
Cup qualified(List<int> winners, {int n = 5, bool previous = true}) {
  var c = Cup.create(options(winners.length, n: n), previous: previous);
  while (c.data['survivors'] == null) {
    final g = c.games.firstWhere((g) => g['win'] == null);
    final int b = g['b'];
    final side = c.team(g['p'][1]) == winners[b] ? 1 : 0;
    c = register(c, g['id'], side, side == 1 ? [7, 11] : [11, 6]).cup;
  }
  return c;
}

Cup league() {
  var c = qualified([0, 1, 2, 3]);
  for (final g in c.finals) {
    c = register(c, g['id'], 0, [11, 4 + g['id'] % 7]).cup;
  }
  return c;
}

void main() {
  test(
    'large unified geometry includes every account and final placeholder',
    () {
      final c = Cup.create(options(4, n: 1024));
      final t = Tree(c, {});
      expect(t.rects, hasLength(4092));
      expect(t.rects.values.last.bottom, lessThan(t.size.height));
      expect(t.rects.values.first.right, lessThan(t.size.width));
      expect(t.at(t.rects.values.last.center), isNull);
    },
  );
  test(
    'legacy schema 2 envelope preserves old referee records after a qualifier correction',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      await db.apply(
        cmd('legacy', 'cup', {
          'config': {...options(1, n: 4), 'target': 2},
        }),
      );
      for (int i = 0; i < 3; i++) {
        final id = 'legacy_$i';
        await db.apply(cmd(id, 'new', {'cup': 'legacy', 'game': i}));
        await change(db, id, 'hand');
        await change(db, id, 'hand');
      }
      final old = await db.rows('SELECT id,state FROM matches ORDER BY id');
      final exported = db.inspect(await db.backup())..remove('sequence');
      final data = jsonEncode(exported);
      await db.restore(
        jsonEncode({
          'data': data,
          'sha256': sha256.convert(utf8.encode(data)).toString(),
        }),
      );
      expect(await db.rows('SELECT id,state FROM matches ORDER BY id'), old);
      await db.apply(
        cmd('legacy', 'result', {
          'revision': 0,
          'game': 0,
          'side': 1,
          'scores': [],
          'confirm': true,
        }),
      );
      expect(
        (await db.one(
          'SELECT game FROM matches WHERE id=?',
          'legacy_2',
        ))['game'],
        isNull,
      );
      expect(await db.rows('SELECT id,state FROM matches ORDER BY id'), old);
      await db.restore(await db.backup());
      expect(await db.rows('SELECT id,state FROM matches ORDER BY id'), old);
      expect(
        (await db.rows(
          'SELECT winner FROM fixtures WHERE game=2',
        )).single['winner'],
        isNull,
      );
    },
  );

  test('contacts open only the specified destinations', () {
    expect(links, {
      '@dawudisin': 'https://t.me/dawudisin',
      '@zeroclub061': 'https://www.instagram.com/zeroclub061/',
      '09375397159': 'https://wa.me/989375397159',
    });
  });
  for (int accounts = 1; accounts <= 4; accounts++) {
    test(
      'one connected canvas for $accounts accounts, odd byes and pending rounds',
      () {
        final draw = Cup.create(options(accounts), previous: true);
        final tree = Tree(draw, {});
        expect(tree.rects.length, accounts * 7);
        expect(
          draw.games.where((g) => g['p'].length == 1).length,
          accounts * 3,
        );
        final c = qualified(List.generate(accounts, (i) => i));
        final complete = Tree(c, {});
        expect(complete.rects.length, c.games.length);
        for (final g in c.games) {
          final r = complete.rects[g['id']]!;
          expect((Offset.zero & complete.size).contains(r.bottomRight), true);
          expect(complete.at(r.center), g['p'].length == 1 ? null : g['id']);
        }
        expect(
          List<int>.from(c.data['survivors']).map(c.team),
          List.generate(accounts, (i) => i),
        );
        if (accounts > 2) {
          expect(c.finals.length, accounts == 3 ? 3 : 6);
        }
      },
    );
  }
  test('two-team and mixed finals remove only a losing account at a time', () {
    for (final leaders in [
      [0, 1],
      [0, 0, 1, 1],
      [0, 0, 1, 2],
    ]) {
      var c = qualified(leaders);
      while (c.data['champ'] == null) {
        final live = c.data['alive'].length;
        final g = c.finals.last;
        c = register(c, g['id'], 0, []).cup;
        expect(c.data['alive'].length, live - 1);
      }
      expect(c.finals.every((g) => g['win'] != null), true);
      final fix = register(c, c.finals.first['id'], 1, []);
      expect(fix.cup.finals.first['win'], c.finals.first['p'][1]);
    }
  });
  test(
    'three-way tie and duel correction, preserve independent league scores',
    () {
      var c = qualified([0, 1, 2]);
      for (final g in c.finals) {
        c = register(
          c,
          g['id'],
          c.team(g['p'][0]) == 0 && c.team(g['p'][1]) == 2 ? 1 : 0,
          [],
        ).cup;
      }
      expect(c.finals.last['duel'], true);
      c = register(c, c.finals.last['id'], 2, [1, 2, 3]).cup;
      expect(c.data['champ'], 2);
      c = register(c, c.finals.last['id'], 0, []).cup;
      expect(c.data['champ'], 0);
      final corrected = register(c, c.finals.first['id'], 1, []);
      expect(corrected.invalidated, 1);
      expect(corrected.cup.data['champ'], 1);
      expect(corrected.cup.finals.length, 3);
      expect(league().data['champ'], 0);
    },
  );
  test(
    'direct results, stale writes, score edits, confirmed rollback and completion',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      await db.apply(cmd('cup1', 'cup', {'config': options(1, n: 4)}));
      Future<Json> read() async => jsonDecode(
        (await db.one('SELECT state FROM cups WHERE id=?', 'cup1'))['state'],
      );
      Future<void> win(
        int i,
        int rev, {
        int side = 0,
        List<int> scores = const [],
        bool confirm = false,
      }) => db.apply(
        cmd('cup1', 'result', {
          'game': i,
          'revision': rev,
          'side': side,
          'scores': scores,
          'confirm': confirm,
        }),
      );
      await win(0, 0);
      await expectLater(win(1, 0), throwsStateError);
      await expectLater(win(1, 1, scores: [4]), throwsStateError);
      await win(1, 1, scores: [11, 4]);
      final state = await read();
      expect(state['games'][2]['p'], [
        state['games'][0]['win'],
        state['games'][1]['win'],
      ]);
      expect(state['games'][0]['scores'], isEmpty);
      expect(state['games'][1]['scores'], [11, 4]);
      expect(await db.rows('SELECT * FROM matches'), isEmpty);
      await win(2, 2);
      await win(0, 3, scores: [11, 7]);
      final before = await read();
      expect(before['champ'], isNotNull);
      await expectLater(win(0, 4, side: 1), throwsStateError);
      expect(await read(), before);
      await win(0, 4, side: 1, confirm: true);
      expect((await read())['champ'], isNull);
      expect((await read())['games'][2]['win'], isNull);
      await win(2, 5);
      final updated = await read();
      await db.restore(await db.backup());
      expect(await read(), updated);
    },
  );
  test(
    'upgrade preserves legacy results, delete completed and unfinished cups atomically and restore survivors',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      final file = File('${dir.path}/arena.db');
      var db = Store(NativeDatabase(file));
      for (final id in ['old', 'keep', 'unfinished']) {
        await db.apply(
          cmd(id, 'cup', {
            'config': {...options(1, n: 2, title: id), 'target': 2},
          }),
        );
      }
      await db.apply(cmd('old_0', 'new', {'cup': 'old', 'game': 0}));
      await change(db, 'old_0', 'hand');
      await change(db, 'old_0', 'hand');
      await db.apply(cmd('ref', 'new', {'config': config}));
      await change(db, 'ref', 'hand');
      final original = await db.rows('SELECT * FROM cups');
      await db.close();
      db = Store(NativeDatabase(file));
      addTearDown(() async {
        await db.close();
        await dir.delete(recursive: true);
      });
      expect(await db.rows('SELECT * FROM cups'), original);
      expect(jsonDecode(original.first['state'])['champ'], isNotNull);
      final ref = (await db.one(
        'SELECT state FROM matches WHERE id=?',
        'ref',
      ))['state'];
      Future<void> remove(String id, String name) =>
          db.apply(cmd(id, 'deleteCup', {'title': name}));
      await expectLater(remove('old', 'other'), throwsStateError);
      await db.customStatement(
        "CREATE TRIGGER fail BEFORE DELETE ON finance BEGIN SELECT RAISE(ABORT,'test'); END",
      );
      await expectLater(remove('old', 'old'), throwsA(anything));
      expect(await db.history('old_0'), isNotEmpty);
      await db.customStatement('DROP TRIGGER fail');
      await remove('old', 'old');
      await remove('unfinished', 'unfinished');
      for (int pass = 0; pass < 2; pass++) {
        if (pass == 1) {
          await db.restore(await db.backup());
        }
        expect(await db.rows('SELECT * FROM cups'), [original[1]]);
        for (final t in [
          'accounts',
          'seats',
          'fixtures',
          'finance',
          'brackets',
        ]) {
          expect(
            (await db.rows('SELECT DISTINCT cup FROM $t')).single['cup'],
            'keep',
          );
        }
        expect(await db.history('old_0'), isEmpty);
        expect(
          (await db.rows('SELECT state FROM matches')).single['state'],
          ref,
        );
        expect(await db.rows('SELECT * FROM teams'), hasLength(4));
        expect(await db.rows('PRAGMA foreign_key_check'), isEmpty);
      }
    },
  );
}
