import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:arena/core/database/store.dart';
import 'package:arena/engines/game.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const config = {
  'target': 2,
  'players': 3,
  'names': ['الف', 'ب'],
  'shah': false,
  'auto': true,
  'cards': {'آنتن': 1},
};
Json cmd(String id, String op, [Json args = const {}]) => {
  'id': id,
  'time': 1000,
  'op': op,
  ...args,
};
Future<void> change(Store db, String id, String op, [int side = 0]) async {
  final r = await db.one('SELECT revision FROM matches WHERE id=?', id);
  await db.apply(cmd(id, op, {'rev': r['revision'], 'side': side}));
}

void main() {
  test(
    'v1 to v2 migration, durable timer, duplicate revision and transactional undo/redo',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      final file = File('${dir.path}/game.db');
      var db = Store(NativeDatabase(file));
      await db.apply(cmd('m', 'new', {'config': config}));
      await change(db, 'm', 'hand');
      await expectLater(
        db.apply(cmd('m', 'hand', {'rev': 1, 'side': 0})),
        throwsStateError,
      );
      await db.customStatement('DROP INDEX fixture_round');
      await db.customStatement('PRAGMA user_version=1');
      await db.close();
      db = Store(NativeDatabase(file));
      final Json state = jsonDecode(
        (await db.one('SELECT state FROM matches WHERE id=?', 'm'))['state'],
      );
      expect(state.elapsedAt(6000), 0);
      expect(state.high, 1);
      expect(
        await db.rows("SELECT * FROM sqlite_master WHERE name='fixture_round'"),
        isNotEmpty,
      );
      await change(db, 'm', 'undo');
      await change(db, 'm', 'redo');
      expect((await db.history('m')).length, 4);
      await db.close();
      await dir.delete(recursive: true);
    },
  );
  test(
    'end to end tournament with replays, backup and rollback of corrupted journal',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      final params = {
        ...config,
        'names': ['a', 'b', 'c', 'd', 'e'],
        'title': 'جام',
        'date': '2026',
        'seed': 7,
        'lives': 4,
        'approved': true,
        'fee': 20,
        'percent': 10,
        'rosters': {},
      };
      await db.apply(cmd('c', 'cup', {'config': params}));
      Future<Json> state() async => jsonDecode(
        (await db.one('SELECT state FROM cups WHERE id=?', 'c'))['state'],
      );
      while ((await state())['champ'] == null) {
        final g = (await state())['games'].firstWhere((v) => v['win'] == null);
        final id = "c_${g['id']}";
        await db.apply(cmd(id, 'new', {'cup': 'c', 'game': g['id']}));
        await change(db, id, 'replay');
        await change(db, id, 'hand');
        await change(db, id, 'hand');
        await change(db, id, 'undo');
        await change(db, id, 'redo');
      }
      final original = await state();
      final raw = await db.backup();
      await db.restore(raw);
      expect(await state(), original);
      await expectLater(db.restore('xxx'), throwsFormatException);
      final data = db.inspect(raw);
      data['commands'].add({'op': 'invalid'});
      final bad = jsonEncode(data);
      await expectLater(
        db.restore(
          jsonEncode({
            'data': bad,
            'sha256': sha256.convert(utf8.encode(bad)).toString(),
          }),
        ),
        throwsA(anything),
      );
      expect(await state(), original);
      expect((await db.rows('SELECT * FROM accounts')).length, 20);
    },
  );
  test('cube and inventory transactions, card undo, redo and branch', () async {
    final db = Store(NativeDatabase.memory());
    addTearDown(db.close);
    await db.apply(
      cmd('a', 'new', {
        'config': {...config, 'shah': true, 'target': 21},
      }),
    );
    await db.apply(cmd('a', 'raise', {'rev': 1, 'side': 1, 'value': 2}));
    await change(db, 'a', 'accept');
    await db.apply(cmd('a', 'use', {'rev': 3, 'side': 1, 'card': 'خالی بازی'}));
    await change(db, 'a', 'undo');
    await change(db, 'a', 'redo');
    expect(
      (await db.rows(
        'SELECT delta FROM tokens ORDER BY event',
      )).map((e) => e['delta']),
      [2, -1, 1, -1],
    );
    await change(db, 'a', 'undo');
    await change(db, 'a', 'hand');
    await expectLater(change(db, 'a', 'redo'), throwsA(anything));
  });
}
