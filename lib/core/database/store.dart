import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import '../../engines/tournament.dart';
import '../../engines/game.dart';
import '../../engines/results.dart';
part 'commands.dart';
part 'organizer.dart';

const schema = [
  'CREATE TABLE events(id INTEGER PRIMARY KEY, owner TEXT NOT NULL, kind TEXT NOT NULL, at_ms INTEGER NOT NULL, command TEXT NOT NULL, previous TEXT, result TEXT NOT NULL, parent INTEGER REFERENCES events)',
  'CREATE INDEX history ON events(owner,id)',
  'CREATE TABLE teams(name TEXT PRIMARY KEY, active INTEGER NOT NULL)',
  'CREATE TABLE players(team TEXT REFERENCES teams, ordinal INTEGER, name TEXT NOT NULL, PRIMARY KEY(team,ordinal))',
  'CREATE TABLE settings(name TEXT PRIMARY KEY, value TEXT NOT NULL)',
  'CREATE TABLE cups(id TEXT PRIMARY KEY, config TEXT NOT NULL, state TEXT NOT NULL)',
  'CREATE TABLE finance(cup TEXT PRIMARY KEY REFERENCES cups, fee INTEGER, percent INTEGER, total INTEGER, commission INTEGER, prize INTEGER)',
  'CREATE TABLE brackets(cup TEXT REFERENCES cups, b INTEGER, PRIMARY KEY(cup,b))',
  'CREATE TABLE accounts(cup TEXT, entry INTEGER, b INTEGER, team TEXT REFERENCES teams, PRIMARY KEY(cup,entry), UNIQUE(cup,b,team), FOREIGN KEY(cup,b) REFERENCES brackets)',
  'CREATE TABLE fixtures(cup TEXT REFERENCES cups, game INTEGER, b INTEGER, round INTEGER, winner INTEGER, PRIMARY KEY(cup,game), FOREIGN KEY(cup,winner) REFERENCES accounts)',
  'CREATE TABLE seats(cup TEXT, game INTEGER, entry INTEGER, PRIMARY KEY(cup,game,entry), FOREIGN KEY(cup,game) REFERENCES fixtures ON DELETE CASCADE, FOREIGN KEY(cup,entry) REFERENCES accounts)',
  'CREATE TABLE matches(id TEXT PRIMARY KEY, cup TEXT, game INTEGER, config TEXT NOT NULL, state TEXT NOT NULL, head INTEGER REFERENCES events, redo TEXT NOT NULL, revision INTEGER NOT NULL REFERENCES events, UNIQUE(cup,game), FOREIGN KEY(cup,game) REFERENCES fixtures)',
  'CREATE TABLE scores(match TEXT REFERENCES matches, side INTEGER, score INTEGER, tokens INTEGER CHECK(tokens>=0), PRIMARY KEY(match,side))',
  'CREATE TABLE inventory(match TEXT REFERENCES matches,side INTEGER, card TEXT, remaining INTEGER CHECK(remaining>=0),PRIMARY KEY(match,side,card))',
  'CREATE TABLE tokens(event INTEGER REFERENCES events,side INTEGER,delta INTEGER, PRIMARY KEY(event,side))',
  'CREATE VIEW rounds AS SELECT DISTINCT cup,b,round FROM fixtures',
  'CREATE VIEW cards AS SELECT id,owner,kind,json_extract(command,\'\$.card\') AS card FROM events WHERE kind IN  (\'use\',\'resolve\')',
  'CREATE VIEW cubes AS SELECT * FROM events WHERE kind IN (\'raise\',\'accept\',\'reject\')',
  'CREATE VIEW attempts AS SELECT * FROM events WHERE kind IN (\'hit\',\'miss\')',
  'CREATE VIEW timers AS SELECT id,json_extract(state,\'\$.elapsed\') AS elapsed,json_extract(state,\'\$.since\') AS since FROM matches',
];

class Store extends GeneratedDatabase {
  Store(super.executor);
  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => [];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      for (final sql in schema) {
        await customStatement(sql);
      }
      await upgrade();
    },
    onUpgrade: (m, from, to) async {
      check(from == 1 && to == 2);
      await upgrade();
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys=ON');
    },
  );
  Future<void> upgrade() => customStatement(
    'CREATE INDEX IF NOT EXISTS fixture_round ON fixtures(cup,b,round)',
  );
  Future<List<Json>> rows(String sql, [List<Object> args = const []]) async =>
      (await customSelect(
        sql,
        variables: [
          for (final arg in args)
            if (arg is int)
              Variable.withInt(arg)
            else
              Variable.withString(arg as String),
        ],
      ).get()).map((r) => r.data).toList();
  Future<Json> one(String sql, Object arg) async =>
      (await rows(sql, [arg])).single;
  Future<void> put(String sql, List args) => customStatement(sql, args);
  Future<void> apply(Json command) => transaction(
    () => _execute({
      ...command,
      'rules': 3,
      if (command['op'] == 'cup' || command['op'] == 'redraw')
        'tournamentRules': 4,
    }),
  );
  Future<List<Json>> history(String id) =>
      rows('SELECT * FROM events WHERE owner=? ORDER BY id DESC', [id]);
  Future<String> backup() async {
    final journal = await rows(
      "SELECT id,command FROM events WHERE kind!='progress' ORDER BY id",
    );
    final root = jsonEncode({
      'sequence': [for (final row in journal) row['id']],
      'schema': schemaVersion,
      'created': DateTime.now().toIso8601String(),
      'commands': [for (final r in journal) jsonDecode(r['command'])],
    });
    return jsonEncode({
      'data': root,
      'sha256': sha256.convert(utf8.encode(root)).toString(),
    });
  }

  Json inspect(String file) {
    final obj = jsonDecode(file);
    final String raw = obj['data'];
    check(sha256.convert(utf8.encode(raw)).toString() == obj['sha256']);
    final Json data = jsonDecode(raw);
    check(data['schema'] == schemaVersion && data['commands'] is List);
    DateTime.parse(data['created']);
    return data;
  }

  Future<void> restore(String file) async {
    final data = inspect(file);
    final List commands = data['commands'];
    final List? sequence = data['sequence'];
    check(sequence == null || sequence.length == commands.length);
    await transaction(() async {
      for (final t in [
        'tokens',
        'inventory',
        'scores',
        'matches',
        'seats',
        'fixtures',
        'accounts',
        'brackets',
        'finance',
        'cups',
        'players',
        'teams',
        'settings',
        'events',
      ]) {
        await customStatement('DELETE FROM $t');
      }
      final revisionMap = <int, int>{};
      int nextId = 1;
      for (int i = 0; i < commands.length; i++) {
        final Json cmd = commands[i];
        if (sequence != null) {
          if (cmd['rev'] != null) cmd['rev'] = revisionMap[cmd['rev']]!;
          revisionMap[sequence[i]] = nextId;
        }
        await _execute(cmd);
        if (sequence != null) {
          nextId = (await rows(
            'SELECT max(id)+1 AS n FROM events',
          )).single['n'];
        }
      }
      check(
        (await rows('PRAGMA foreign_key_check')).isEmpty &&
            (await rows('PRAGMA integrity_check')).single.values.first == 'ok',
      );
    });
  }
}
