import 'dart:convert';
import 'package:arena/core/database/store.dart';
import 'package:arena/engines/game.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'rules_test.dart' show game, act;
import 'storage_test.dart' show cmd, config, change;

Json atPoint({bool shah = false}) =>
    act(act(game(shah), 'correct', 0, 10), 'correct', 1, 6);
Future<Json> read(Store db) async => jsonDecode(
  (await db.one('SELECT state FROM matches WHERE id=?', 'm'))['state'],
);

void main() {
  test('standard retention reaches target and ends the match', () {
    final s = act(atPoint(), 'hand');
    expect(s['scores'], [11, 6]);
    expect(s['winner'], 0);
    expect(s.closed, isTrue);
    expect(s['duel'], isFalse);
    expect(s.canReplay(0), isFalse);
    expect(() => act(s, 'hand', 1), throwsStateError);
  });
  test(
    'standard find deducts three, gives no point, transfers ownership and resets allowances',
    () {
      final before = act(atPoint(), 'replay');
      final s = act(before, 'hand', 1);
      expect(before['scores'], [10, 6]);
      expect(s['scores'], [7, 6]);
      expect(s['holder'], 1);
      expect(s['hand'], 2);
      expect(s.closed, isFalse);
      expect(s['duel'], isFalse);
      expect(s['used'], [0, 0]);
      expect(s.quota, 3);
      expect(s.canReplay(0), isFalse);
      expect(s.canReplay(1), isTrue);
      expect(act(s, 'hand', 1)['scores'], [7, 7]);
    },
  );
  test('reversed roles and small targets never yield negative scores', () {
    for (final target in [2, 3, 4, 5, 17, 999]) {
      final s = act(
        act(game(false, target), 'correct', 1, target - 1),
        'role',
        1,
      );
      final found = act(s, 'hand');
      expect(found['scores'], [0, target <= 4 ? 0 : target - 4]);
      expect(found.holder, 0);
      expect(found.closed, isFalse);
      expect(act(s, 'hand', 1)['winner'], 1);
    }
  });
  test(
    'only the holder at point triggers deduction, with both at point the next hand remains doubled',
    () {
      final guesserAtPoint = act(game(), 'correct', 1, 10);
      expect(act(guesserAtPoint, 'hand')['scores'], [1, 10]);
      final tied = act(guesserAtPoint, 'correct', 0, 10);
      final found = act(tied, 'hand', 1);
      expect(found['scores'], [7, 10]);
      expect(found.quota, 6);
      expect(found.closed, isFalse);
      expect(act(found, 'hand', 1)['winner'], 1);
    },
  );
  test(
    'independent Shah Gol retains for victory or starts a duel with scores intact',
    () {
      final before = act(atPoint(shah: true), 'replay');
      final won = act(before, 'hand');
      expect(won['winner'], 0);
      expect(won['scores'], [11, 6]);
      final duel = act(before, 'hand', 1);
      expect(duel['duel'], isTrue);
      expect(duel['scores'], [10, 6]);
      expect(duel['tokens'], before['tokens']);
      expect(duel.closed, isFalse);
      expect(duel.canReplay(0), isFalse);
      expect(() => act(duel, 'replay'), throwsStateError);
    },
  );
  for (final shah in [false, true]) {
    test(
      'only current holder can use normal and doubled quotas, shah=$shah',
      () {
        for (final players in [1, 3, 5]) {
          for (final special in [false, true]) {
            var s = game(shah)..['players'] = players;
            if (special) {
              s = act(s, 'correct', 0, 10);
            }
            final quota = players * (special ? 2 : 1);
            expect(s.quota, quota);
            expect(s.canReplay(1), isFalse);
            expect(() => act(s, 'replay', 1), throwsStateError);
            expect(s['used'], [0, 0]);
            for (int i = 0; i < quota; i++) {
              expect(s.canReplay(0), isTrue);
              s = act(s, 'replay');
            }
            expect(s.canReplay(0), isFalse);
            expect(() => act(s, 'replay'), throwsStateError);
            s = act(s, 'role', 1);
            expect(s.canReplay(1), isTrue);
            expect(() => act(s, 'replay'), throwsStateError);
            s = act(s, 'replay', 1);
            expect(s['used'], [quota, 1]);
            s = act(s, 'role');
            expect(s.canReplay(0), isFalse);
            expect(s.canReplay(1), isFalse);
          }
        }
      },
    );
    test(
      'undo and redo restore roles, quotas, used counters and the final hand, shah=$shah',
      () async {
        final db = Store(NativeDatabase.memory());
        addTearDown(db.close);
        await db.apply(
          cmd('m', 'new', {
            'config': {...config, 'target': 11, 'shah': shah},
          }),
        );
        await db.apply(cmd('m', 'correct', {'rev': 1, 'side': 0, 'value': 10}));
        await change(db, 'm', 'replay');
        final held = await read(db);
        await expectLater(change(db, 'm', 'replay', 1), throwsStateError);
        expect(await read(db), held);
        expect(await db.history('m'), hasLength(3));
        await change(db, 'm', 'role', 1);
        await change(db, 'm', 'replay', 1);
        expect((await read(db))['used'], [1, 1]);
        await change(db, 'm', 'undo');
        await change(db, 'm', 'undo');
        expect(await read(db), held);
        await change(db, 'm', 'redo');
        await change(db, 'm', 'redo');
        final swapped = await read(db);
        expect(swapped.holder, 1);
        expect(swapped['used'], [1, 1]);
        await change(db, 'm', 'role');
        await change(db, 'm', 'hand', 1);
        final result = await read(db);
        expect(result['scores'], shah ? [10, 0] : [7, 0]);
        expect(result['duel'], shah);
        expect(result['used'], [0, 0]);
        await change(db, 'm', 'undo');
        final restored = await read(db);
        expect(restored.holder, 0);
        expect(restored['used'], [1, 1]);
        expect(restored.quota, 6);
        expect(restored.canReplay(0), isTrue);
        expect(restored.canReplay(1), isFalse);
        await change(db, 'm', 'redo');
        expect(await read(db), result);
        await db.restore(await db.backup());
        expect(await read(db), result);
      },
    );
  }
  test(
    'blank hands and cube rejection reset counters and transfer permissions',
    () {
      final blank = act(act(game(), 'replay'), 'blank', 1);
      expect(blank.canReplay(1), isTrue);
      expect(blank['used'], [0, 0]);
      final offered = act(act(game(true), 'replay'), 'raise', 1, 2);
      expect(offered.canReplay(0), isFalse);
      expect(() => act(offered, 'replay'), throwsStateError);
      final rejected = act(offered, 'reject');
      expect(rejected.canReplay(1), isTrue);
      expect(rejected.canReplay(0), isFalse);
      expect(rejected['used'], [0, 0]);
      final pending = act(rejected, 'use', 1, 0, 'خالی بازی');
      expect(pending.canReplay(1), isFalse);
      expect(act(pending, 'resolve', 1).canReplay(1), isTrue);
    },
  );
  test(
    'unversioned backup retains old scores and replays, resumed play uses new rules',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      final payload = jsonEncode({
        'schema': 2,
        'created': '2026-12-23',
        'commands': [
          cmd('m', 'new', {
            'config': {...config, 'target': 11},
          }),
          cmd('m', 'correct', {'rev': 1, 'side': 0, 'value': 10}),
          cmd('m', 'replay', {'rev': 2, 'side': 1}),
          cmd('m', 'hand', {'rev': 3, 'side': 1}),
        ],
      });
      await db.restore(
        jsonEncode({
          'data': payload,
          'sha256': sha256.convert(utf8.encode(payload)).toString(),
        }),
      );
      expect((await read(db))['scores'], [10, 1]);
      await change(db, 'm', 'undo');
      expect((await read(db))['used'], [0, 1]);
      await expectLater(
        db.apply(cmd('m', 'replay', {'rev': 5, 'side': 1, 'handRules': 1})),
        throwsStateError,
      );
      await change(db, 'm', 'hand', 1);
      final current = await read(db);
      expect(current['scores'], [7, 0]);
      await db.restore(await db.backup());
      expect(await read(db), current);
    },
  );
}
