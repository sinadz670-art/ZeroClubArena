part of 'store.dart';

extension Commands on Store {
  Future<void> person(String name, [List? roster]) async {
    check(name.trim().isNotEmpty);
    await put(
      'INSERT INTO teams VALUES(?,1) ON CONFLICT(name) DO UPDATE SET active=1',
      [name],
    );
    if (roster == null) return;
    await put('DELETE FROM players WHERE team=?', [name]);
    for (int i = 0; i < roster.length; i++) {
      await put('INSERT INTO players VALUES(?,?,?)', [
        name,
        i,
        roster[i] as String,
      ]);
    }
  }

  Future<void> fixtures(String id, Cup c, {Cup? previous}) async {
    await put('UPDATE cups SET state=? WHERE id=?', [jsonEncode(c.data), id]);
    final existing = await rows(
      'SELECT game,winner FROM fixtures WHERE cup=? ORDER BY game',
      [id],
    );
    if (existing.length > c.games.length) {
      await put('DELETE FROM fixtures WHERE cup=? AND game>=?', [
        id,
        c.games.length,
      ]);
    }
    for (final g in c.games) {
      if (g['id'] < existing.length) {
        if (existing[g['id']]['winner'] != g['win']) {
          await put('UPDATE fixtures SET winner=? WHERE cup=? AND game=?', [
            g['win'],
            id,
            g['id'],
          ]);
        }
        if (previous != null &&
            jsonEncode(previous.games[g['id']]['p']) != jsonEncode(g['p'])) {
          await put('DELETE FROM seats WHERE cup=? AND game=?', [id, g['id']]);
          for (final e in g['p']) {
            if (e != null) {
              await put('INSERT INTO seats VALUES(?,?,?)', [id, g['id'], e]);
            }
          }
        }
        continue;
      }
      await put('INSERT INTO fixtures VALUES(?,?,?,?,?)', [
        id,
        g['id'],
        g['b'],
        g['r'],
        g['win'],
      ]);
      for (final e in g['p']) {
        if (e == null) continue;
        await put('INSERT INTO seats VALUES(?,?,?)', [id, g['id'], e]);
      }
    }
  }

  Future<void> _execute(Json cmd) async {
    final String id = cmd['id'], op = cmd['op'];
    final int time = cmd['time'];
    check(time > 0 && id.isNotEmpty && time < 8640000000000000);
    if (op == 'cup' || op == 'new' && cmd['cup'] == null) {
      final Json config = cmd['config'];
      check(
        config['shah'] is bool &&
            config['auto'] is bool &&
            config['names'] is List,
      );
      Map<String, String>.from(config['descriptions'] ?? {});
      final rosters = Map<String, dynamic>.from(config['rosters'] ?? {});
      for (final entry in rosters.values) {
        List<String>.from(entry);
      }
      if (op == 'cup') {
        check(config['priority'] == null || config['priority'] is bool);
        for (final key in ['champ', 'survivors', 'alive', 'format']) {
          check(!config.containsKey(key));
        }
      }
    }
    final seq = (await rows(
      'SELECT coalesce(max(id),0)+1 AS n FROM events',
    )).first['n'];
    Future<void> log(Object? old, Object after, [int? parent]) =>
        put('INSERT INTO events VALUES(?,?,?,?,?,?,?,?)', [
          seq,
          id,
          op,
          time,
          jsonEncode(cmd),
          jsonEncode(old),
          jsonEncode(after),
          parent,
        ]);
    if (op == 'directory') {
      await importDirectory(cmd['names'], cmd['rosters']);
      await log(null, cmd);
      return;
    }
    if (op == 'deleteCup') {
      await deleteCup(id, cmd['title']);
      return;
    }
    if (op == 'redraw') {
      final record = await one('SELECT state,config FROM cups WHERE id=?', id);
      final old = Cup(jsonDecode(record['state']));
      check(
        cmd['confirm'] == true &&
            cmd['revision'] == (old.data['revision'] ?? 0) &&
            !old.started &&
            (await rows('SELECT id FROM matches WHERE cup=?', [id])).isEmpty,
        'تغییر حساب‌ها پس از شروع مجاز نیست',
      );
      final Json config = {
        ...jsonDecode(record['config']) as Json,
        'counts': cmd['counts'],
        'seed': cmd['seed'],
        'approved': cmd['approved'] == true,
      };
      final c = Cup.create(config, previous: cmd['tournamentRules'] != 4);
      config['lives'] = c.lives;
      c.data['revision'] = (old.data['revision'] ?? 0) + 1;
      for (final table in ['fixtures', 'accounts', 'brackets']) {
        await put('DELETE FROM $table WHERE cup=?', [id]);
      }
      await put('UPDATE cups SET config=? WHERE id=?', [
        jsonEncode(config),
        id,
      ]);
      await writeAccounts(id, c);
      await fixtures(id, c);
      await log(old.data, c.data);
      return;
    }
    if (op == 'result') {
      final c = Cup(
        jsonDecode(
          (await one('SELECT state FROM cups WHERE id=?', id))['state'],
        ),
      );
      check(
        cmd['revision'] == (c.data['revision'] ?? 0),
        'جدول تغییر کرده است. دوباره انتخاب کنید',
      );
      final change = register(c, cmd['game'], cmd['side'], cmd['scores']);
      check(
        change.invalidated == 0 || cmd['confirm'] == true,
        'تأیید حذف نتایج وابسته لازم است',
      );
      await saveResult(id, c, change);
      await log({
        ...c.games[cmd['game']],
        if (change.affected.isNotEmpty) 'affected': change.affected,
      }, change.cup.games[cmd['game']]);
      return;
    }
    if (op == 'team' || op == 'hide') {
      final name = cmd['name'] as String;
      final prior = await rows('SELECT * FROM players WHERE team=?', [name]);
      if (op == 'team') {
        await person(name, cmd['roster']);
      } else {
        await put('UPDATE teams SET active=0 WHERE name=?', [name]);
      }
      await log(prior, cmd);
      return;
    }
    if (op == 'prefs') {
      final v = cmd['value'];
      check(
        v['players'] is int &&
            v['target'] is int &&
            v['auto'] is bool &&
            v['custom'] is Map,
      );
      Map<String, String>.from(v['custom']);
      await log(await rows('SELECT * FROM settings'), v);
      await put('INSERT OR REPLACE INTO settings VALUES(?,?)', [
        'prefs',
        jsonEncode(v),
      ]);
      return;
    }
    if (op == 'cup') {
      final Json config = cmd['config'];
      final c = Cup.create(
        config,
        legacy: cmd['rules'] != 3,
        previous: cmd['tournamentRules'] != 4,
      );
      if (cmd['converted'] == true) {
        check(cmd['confirm'] == true && c.knockout);
        for (final g in cmd['qualifiers'] ?? []) {
          final current = c.games[g['id']];
          check(
            current['b'] >= 0 && jsonEncode(current['p']) == jsonEncode(g['p']),
          );
          c.finish(g['id'], g['p'].indexOf(g['win']), g['scores'] ?? []);
        }
      }
      start(config['names'].take(2).toList(), config);
      check(config['title'] is String && config['date'] is String);
      await put('INSERT INTO cups VALUES(?,?,?)', [
        id,
        jsonEncode(config),
        jsonEncode(c.data),
      ]);
      final m = c.data['money'];
      await put('INSERT INTO finance VALUES(?,?,?,?,?,?)', [
        id,
        m['fee'],
        m['percent'],
        m['total'],
        m['cut'],
        m['prize'],
      ]);
      for (final name in config['names']) {
        if (cmd['converted'] != true) {
          await person(name, config['rosters'][name]);
        }
      }
      await writeAccounts(id, c);
      await fixtures(id, c);
      await log(null, c.data);
      return;
    }
    Json? old;
    late Json s;
    int? head;
    List redo = [];
    String? cup = cmd['cup'];
    int? game = cmd['game'];
    if (op == 'new') {
      Json config;
      bool duel = false;
      if (cup != null) {
        final c = Cup(
          jsonDecode(
            (await one('SELECT state FROM cups WHERE id=?', cup))['state'],
          ),
        );
        final g = c.games[game!];
        check(c.ready(g) && g['win'] == null && id == '${cup}_$game');
        duel = g['duel'];
        config = {
          for (final key in [
            'shah',
            'players',
            'target',
            'auto',
            'cards',
            'descriptions',
          ])
            key: c.data[key],
          'names': [for (final e in g['p']) c.name(e)],
          'rosters': {
            for (final e in g['p']) c.name(e): c.data['rosters'][c.name(e)],
          },
        };
      } else {
        config = cmd['config'];
        for (final name in config['names']) {
          await person(name, config['rosters']?[name]);
        }
      }
      s = start(config['names'], config, duel: duel, now: time);
      await log(null, s);
      await put('INSERT INTO matches VALUES(?,?,?,?,?,?,?,?)', [
        id,
        cup,
        game,
        jsonEncode(config),
        jsonEncode(s),
        null,
        '[]',
        seq,
      ]);
    } else {
      final row = await one('SELECT * FROM matches WHERE id=?', id);
      check(row['revision'] == cmd['rev'], 'این حرکت قبلاً ثبت شده است');
      cup = row['cup'];
      game = row['game'];
      if (cup != null) {
        final Json cupState = jsonDecode(
          (await one('SELECT state FROM cups WHERE id=?', cup))['state'],
        );
        check(cupState['revision'] == null, 'این نتیجه در جدول مدیریت می‌شود');
      }
      old = jsonDecode(row['state']) as Json;
      head = row['head'];
      redo = jsonDecode(row['redo']);
      if (op == 'undo' || op == 'redo') {
        final undo = op == 'undo';
        final int pointer = undo ? head! : redo.removeLast();
        final event = await one('SELECT * FROM events WHERE id=?', pointer);
        s = jsonDecode(event[undo ? 'previous' : 'result']);
        if (undo) {
          redo.add(pointer);
          head = event['parent'];
        } else {
          head = pointer;
        }
      } else {
        check(op != 'abandon' || cup == null);
        s = cmd['rules'] != 3
            ? historicalMove(old, cmd)
            : move(
                old,
                op,
                cmd['side'],
                value: cmd['value'] ?? 0,
                card: cmd['card'] ?? '',
                now: time,
              );
        redo = [];
      }
      await log(old, s, row['head']);
      if (op != 'undo' && op != 'redo') head = seq;
      await put(
        'UPDATE matches SET state=?,head=?,redo=?,revision=? WHERE id=?',
        [jsonEncode(s), head, jsonEncode(redo), seq, id],
      );
      if (cup != null && (s.closed || old.closed)) {
        final record = await one(
          'SELECT config,state FROM cups WHERE id=?',
          cup,
        );
        final c = Cup(jsonDecode(record['state']));
        if (s.closed) {
          c.finish(
            game!,
            s['winner'],
            s['duel'] ? Duel.read(s).hits : s['scores'],
          );
        } else {
          // Only roll back generated fixtures when no started match depends on them.
          final rebuilt = Cup.create(
            jsonDecode(record['config']),
            legacy: !c.fixed,
            previous: !c.knockout,
          );
          final finished = await rows(
            'SELECT game,state FROM matches WHERE cup=? ORDER BY revision',
            [cup],
          );
          for (final m in finished) {
            final Json st = jsonDecode(m['state']);
            if (!st.closed) continue;
            check(
              m['game'] < rebuilt.games.length,
              'ابتدا نتیجه بازی وابسته را برگردانید',
            );
            final g = rebuilt.games[m['game']];
            check(
              jsonEncode(st['names']) ==
                  jsonEncode([for (final e in g['p']) rebuilt.name(e)]),
              'نتیجه در دور بعد استفاده شده است',
            );
            rebuilt.finish(
              m['game'],
              st['winner'],
              st['duel'] ? Duel.read(st).hits : st['scores'],
            );
          }
          for (final m in finished) {
            check(
              m['game'] < rebuilt.games.length &&
                  jsonEncode(jsonDecode(m['state'])['names']) ==
                      jsonEncode([
                        for (final e in rebuilt.games[m['game']]['p'])
                          rebuilt.name(e),
                      ]),
              'دور بعد شروع شده است',
            );
          }

          for (final g in rebuilt.games) {
            final prior = c.games[g['id']];
            check(
              prior['b'] == g['b'] &&
                  (jsonEncode(prior['p']) == jsonEncode(g['p']) ||
                      c.fixed &&
                          g['b'] >= 0 &&
                          (g['p'] as List).indexed.every(
                            (item) =>
                                item.$2 == null ||
                                item.$2 == prior['p'][item.$1],
                          )),
              'ابتدا نتیجه دورهای جدیدتر را بازگردانید',
            );
          }
          c.data
            ..clear()
            ..addAll(rebuilt.data);
        }
        await fixtures(
          cup,
          c,
          previous: c.fixed ? Cup(jsonDecode(record['state'])) : null,
        );
        await put('INSERT INTO events VALUES(?,?,?,?,?,?,?,?)', [
          seq + 1,
          cup,
          'progress',
          time,
          '{}',
          (await one(
            'SELECT result FROM events WHERE id=(SELECT max(id) FROM events WHERE owner=?)',
            cup,
          ))['result'],
          jsonEncode(c.data),
          null,
        ]);
      }
    }
    for (int i = 0; i < 2; i++) {
      await put('INSERT OR REPLACE INTO scores VALUES(?,?,?,?)', [
        id,
        i,
        s['scores'][i],
        s['tokens'][i],
      ]);
      final delta = s['tokens'][i] - (old?['tokens'][i] ?? 0);
      if (delta != 0 ||
          op == 'raise' && i == cmd['side'] && cmd['rules'] == 3) {
        await put('INSERT INTO tokens VALUES(?,?,?)', [seq, i, delta]);
      }
      for (final key in s['stock'][i].keys) {
        if (old?['stock'][i][key] != s['stock'][i][key]) {
          await put('INSERT OR REPLACE INTO inventory VALUES(?,?,?,?)', [
            id,
            i,
            key,
            s['stock'][i][key],
          ]);
        }
      }
    }
  }
}
