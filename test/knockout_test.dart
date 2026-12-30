import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:arena/core/ui.dart';
import 'package:arena/core/database/store.dart';
import 'package:arena/features/bracket.dart';
import 'package:arena/features/accounts.dart';
import 'package:arena/app.dart';
import 'package:arena/engines/results.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'organizer_test.dart' show qualified, options;
import 'organizer_ui_test.dart' show fonts, output, save;
import 'storage_test.dart' show cmd;

Cup finalsFor(List<int> winners) => qualified(winners, n: 4, previous: false);
void main() {
  test('new draws accept only 1,2,4 and charge per unique team', () {
    for (final counts in [
      [1, 2, 4, 1],
      [2, 2, 1, 1],
      [1, 1, 1, 1],
    ]) {
      final c = Cup.create({...options(4, n: 4), 'counts': counts});
      expect(c.lives, counts.reduce((a, b) => a > b ? a : b));
      expect(c.data['money']['entries'], counts.reduce((a, b) => a + b));
      expect(c.data['money']['total'], 2000000);
      expect(c.games.where((g) => g['r'] > 1 && g['p'].length == 1), isEmpty);
    }
    expect(() => planDraw([1, 3, 4], 7), throwsStateError);
    expect(() => Cup.create(options(3)), throwsStateError);
    expect(
      () => Cup.create({
        ...options(4, n: 4),
        'counts': [1, 2, 3, 4],
      }),
      throwsStateError,
    );
  });
  for (final ids in [
    [0],
    [0, 0],
    [0, 1],
    [0, 0, 0, 0],
    [0, 0, 0, 1],
    [0, 0, 1, 1],
    [0, 0, 1, 2],
    [0, 1, 2, 3],
  ]) {
    test('knockout $ids, all possible winner paths', () {
      final base = finalsFor(ids);
      expect(base.data['format'], 'حذفی');
      if (ids.toSet().length == 1) {
        expect(base.finals, isEmpty);
        expect(base.data['champ'], 0);
      } else if (ids.length == 4 && ids.where((v) => v == 0).length <= 2) {
        expect(base.finals.length, 2);
        expect(base.finals.expand((g) => g['p'] as List).toSet().length, 4);
        expect(base.finals, finalsFor(ids).finals);
      }
      void explore(Cup c) {
        final alive = List<int>.from(c.data['alive']);
        final pending = c.finals.where((g) => g['win'] == null).toList();
        if (c.data['champ'] != null) {
          expect(pending, isEmpty);
          expect(alive.map(c.team).toSet(), {c.data['champ']});
          return;
        }
        final g = pending.last;
        expect(g['duel'], false);
        expect(g['p'], hasLength(2));
        expect(c.team(g['p'][0]), isNot(c.team(g['p'][1])));
        for (final side in [0, 1]) {
          final next = register(c, g['id'], side, []).cup;
          expect(next.data['alive'], [...alive]..remove(g['p'][1 - side]));
          explore(next);
        }
      }

      explore(base);
    });
  }
  test(
    'changing a semifinal invalidates only its final and keeps the sibling',
    () {
      var c = finalsFor([0, 1, 2, 3]);
      final first = c.finals.first['id'];
      c = register(c, first, 0, []).cup;
      expect(c.finals.length, 2);
      expect(c.finals.last['win'], isNull);
      c = register(c, first + 1, 0, []).cup;
      c = register(c, first + 2, 1, []).cup;
      final edit = register(c, first, 1, []);
      expect(edit.invalidated, 1);
      expect(edit.cup.finals[1], c.finals[1]);
      expect(edit.cup.data['champ'], isNull);
      expect(edit.cup.finals.last['p'], contains(c.finals.first['p'][1]));
    },
  );
  test(
    'historical three-account qualification and league survive replay',
    () async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      final cfg = options(3, n: 4);
      final old = qualified([0, 1, 2], n: 4);
      final commands = [
        cmd('old', 'cup', {'config': cfg, 'rules': 3}),
        for (final g in old.games.where((g) => g['b'] >= 0))
          cmd('old', 'result', {
            'rules': 3,
            'game': g['id'],
            'revision': g['id'],
            'scores': g['scores'],
            'side': g['p'].indexOf(g['win']),
          }),
      ];
      final data = jsonEncode({
        'schema': 2,
        'created': '2026-12-27',
        'commands': commands,
      });
      await db.restore(
        jsonEncode({
          'data': data,
          'sha256': sha256.convert(utf8.encode(data)).toString(),
        }),
      );
      final stored = await db.one('SELECT state FROM cups WHERE id=?', 'old');
      expect(jsonDecode(stored['state']), old.data);
      await db.restore(await db.backup());
      expect(await db.one('SELECT state FROM cups WHERE id=?', 'old'), stored);
      await expectLater(
        db.apply(cmd('new', 'cup', {'config': cfg})),
        throwsStateError,
      );
    },
  );
  testWidgets('mixed and four-team knockout routes render and hit test', (
    t,
  ) async {
    await t.runAsync(() async {
      await fonts();
      for (final mixed in [false, true]) {
        final c = finalsFor(mixed ? [0, 0, 1, 2] : [0, 1, 2, 3]);
        for (final game in c.finals) {
          final side = mixed && c.team(game['p'][0]) == 0 ? 1 : 0;
          c.finish(game['id'], side, side == 0 ? [11, 7] : [7, 11]);
        }
        final tree = Tree(c, {});
        expect(c.finals.length, 3);
        for (final g in c.finals) {
          expect(tree.at(tree.rects[g['id']]!.center), g['id']);
        }
        if (save) {
          final rec = ui.PictureRecorder();
          tree.paint(Canvas(rec), tree.size);
          final pic = rec.endRecording();
          final image = await pic.toImage(
            tree.size.width.ceil(),
            tree.size.height.ceil(),
          );
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '$output/screenshots/${mixed ? 'mixed' : 'four'}-knockout.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
          image.dispose();
          pic.dispose();
        }
      }
    });
  });
  testWidgets(
    'compact phone, manual and saved entries, override and bulk confirmation',
    (t) async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      final d = Desk(db);
      await t.runAsync(() async {
        await db.apply(cmd('s', 'team', {'name': 'آذر', 'roster': []}));
        await d.load();
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ProviderScope(
          overrides: [arena.overrideWith((_) => d)],
          child: const ArenaApp(),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Finder by(String k) => find.byKey(ValueKey(k));
      await tap(find.text('مدیریت تورنومنت'));
      await tap(find.text('تورنومنت جدید'));
      List<int> counts() =>
          t.widget<AccountList>(find.byType(AccountList)).counts;
      await tap(by('default-2'));
      await t.enterText(by('team-names'), 'پارس');
      await t.pumpAndSettle();
      await tap(by('saved-آذر'));
      expect(counts(), [2, 2]);
      await tap(by('account-0-4'));
      await tap(by('default-1'));
      expect(counts(), [4, 1]);
      await tap(find.text('اعمال به همه تیم‌ها'));
      await tap(find.text('انصراف'));
      expect(counts(), [4, 1]);
      await tap(find.text('اعمال به همه تیم‌ها'));
      await tap(find.text('تأیید'));
      expect(counts(), [1, 1]);
      await tap(by('default-2'));
      expect(counts(), [2, 2]);
      expect(by('default-3'), findsNothing);
      t.view.viewInsets = const FakeViewPadding(bottom: 240);
      await t.pumpAndSettle();
      await t.ensureVisible(by('fee'));
      await t.pumpAndSettle();
      expect(t.getBottomLeft(by('fee')).dy, lessThan(328));
      expect(t.takeException(), isNull);
    },
  );
}
