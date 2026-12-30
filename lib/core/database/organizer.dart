part of 'store.dart';

extension Organizer on Store {
  Future<void> importDirectory(List names, Json rosters) async {
    for (final name in names) {
      await person(name, rosters[name]);
    }
  }

  Future<void> deleteCup(String id, String title) async {
    final Json config = jsonDecode(
      (await one('SELECT config FROM cups WHERE id=?', id))['config'],
    );
    check(config['title'] == title);
    // Keep only the original roster import for deterministic backup replay.
    final directory = jsonEncode({
      'op': 'directory',
      'id': 'directory',
      'names': config['names'],
      'rosters': config['rosters'],
      'time': (await one(
        "SELECT at_ms FROM events WHERE owner=? AND kind='cup'",
        id,
      ))['at_ms'],
    });
    await put(
      "UPDATE events SET owner='directory',kind='directory',command=?,previous=NULL,result=? WHERE owner=? AND kind='cup'",
      [directory, directory, id],
    );
    const matchIds = 'SELECT id FROM matches WHERE cup=?';
    await put(
      'DELETE FROM tokens WHERE event IN (SELECT id FROM events WHERE owner IN ($matchIds))',
      [id],
    );
    for (final table in ['inventory', 'scores']) {
      await put('DELETE FROM $table WHERE match IN ($matchIds)', [id]);
    }
    final matches = await rows(matchIds, [id]);
    await put('DELETE FROM matches WHERE cup=?', [id]);
    for (final m in matches) {
      await put('DELETE FROM events WHERE owner=?', [m['id']]);
    }
    await put('DELETE FROM events WHERE owner=?', [id]);
    for (final table in [
      'seats',
      'fixtures',
      'accounts',
      'brackets',
      'finance',
    ]) {
      await put('DELETE FROM $table WHERE cup=?', [id]);
    }
    await put('DELETE FROM cups WHERE id=?', [id]);
  }

  Future<void> writeAccounts(String id, Cup c) async {
    for (int b = 0; b < c.lives; b++) {
      await put('INSERT INTO brackets VALUES(?,?)', [id, b]);
      for (final t in c.branchTeams(b)) {
        await put('INSERT INTO accounts VALUES(?,?,?,?)', [
          id,
          b * c.n + t,
          b,
          c.data['names'][t],
        ]);
      }
    }
  }

  Future<void> saveResult(String id, Cup old, ResultChange change) async {
    final next = change.cup;
    if (!change.rebuilt ||
        old.fixed &&
            (await rows('SELECT id FROM matches WHERE cup=? LIMIT 1', [
              id,
            ])).isEmpty) {
      await fixtures(id, next, previous: old.fixed ? old : null);
      return;
    }
    // Retain historical referee records even if their old fixture is superseded.
    final records = await rows(
      'SELECT id,game FROM matches WHERE cup=? AND game IS NOT NULL',
      [id],
    );
    await put('UPDATE matches SET game=NULL WHERE cup=?', [id]);
    await put('DELETE FROM fixtures WHERE cup=?', [id]);
    await fixtures(id, next);
    final indices = {
      for (final game in next.games) fixtureKey(game): game['id'],
    };
    for (final record in records) {
      final index = indices[fixtureKey(old.games[record['game']])];
      if (index != null) {
        await put('UPDATE matches SET game=? WHERE id=?', [
          index,
          record['id'],
        ]);
      }
    }
  }
}
