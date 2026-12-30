import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:arena/features/bracket.dart';
import 'package:arena/core/ui.dart';
import 'package:arena/core/database/store.dart';
import 'package:arena/app.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'create and finish a local competition from the full-screen bracket',
    (t) async {
      final db = Store(NativeDatabase.memory());
      final d = Desk(db);
      addTearDown(db.close);
      await d.load();
      await t.pumpWidget(
        ProviderScope(
          overrides: [arena.overrideWith((_) => d)],
          child: const ArenaApp(),
        ),
      );
      Future<void> tap(String label) async {
        final f = find.text(label).first;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap('مدیریت تورنومنت');
      await tap('تورنومنت جدید');
      await t.enterText(find.byType(TextFormField).at(0), 'جام آفلاین');
      await t.enterText(find.byKey(const ValueKey('team-names')), 'ستاره\nآذر');
      await tap('قرعه‌کشی و ساخت جدول');
      expect(d.cups.length, 1);
      await tap('نمایش تمام‌صفحه');
      final canvas = find.byKey(const ValueKey('unified-tree')).last;
      final viewer = t.widget<InteractiveViewer>(canvas);
      final tree = Tree(Cup(d.cups.values.first), {});
      final point = MatrixUtils.transformPoint(
        viewer.transformationController!.value,
        tree.rects[0]!.center,
      );
      await t.tapAt(t.getTopLeft(canvas) + point);
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      final winner = find.byKey(const ValueKey('winner-0'));
      await t.ensureVisible(winner);
      await t.tap(winner);
      await t.pumpAndSettle();
      await tap('ثبت نتیجه');
      expect(find.byTooltip('خروج از تمام‌صفحه'), findsOneWidget);
      expect(d.matches, isEmpty);
      final champ = d.cups.values.first['champ'];
      expect(champ, isNotNull);
      await t.tap(find.byTooltip('خروج از تمام‌صفحه'));
      await t.pumpAndSettle();
      await tap('اصلاح نتایج');
      await t.tap(find.textContaining('برنده •').first);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('winner-1')));
      await t.pumpAndSettle();
      await tap('ثبت نتیجه');
      await tap('تأیید');
      expect(d.cups.values.first['champ'], isNotNull);
      expect(d.cups.values.first['champ'], isNot(champ));
    },
  );

  testWidgets('standard point, holder-only buttons and restored counters', (
    t,
  ) async {
    final db = Store(NativeDatabase.memory());
    addTearDown(db.close);
    final desk = Desk(db);
    await db.apply({
      'op': 'new',
      'time': 1,
      'id': 'standard',
      'config': {
        'names': ['آذر', 'ستاره'],
        'target': 11,
        'players': 3,
        'shah': false,
        'auto': false,
        'cards': {},
      },
    });
    for (final (i, score) in [10, 6].indexed) {
      await db.apply({
        'op': 'correct',
        'time': 2 + i,
        'id': 'standard',
        'side': i,
        'value': score,
        'rev': i + 1,
      });
    }
    await desk.load();
    await t.pumpWidget(
      ProviderScope(
        overrides: [arena.overrideWith((_) => desk)],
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

    await tap(find.text('آذر • ستاره'));
    final buttons = find.byType(OutlinedButton);
    void permissions(int holder) {
      expect(buttons, findsNWidgets(2));
      for (int i = 0; i < 2; i++) {
        expect(
          t.widget<OutlinedButton>(buttons.at(i)).onPressed != null,
          i == holder,
        );
      }
    }

    Json state() => desk.matches['standard']!['s'];
    permissions(0);
    expect(find.text('حفظ گل'), findsOneWidget);
    await tap(buttons.first);
    expect(state()['used'], [1, 0]);
    await tap(find.text('پیدا کرد'));
    expect(state()['scores'], [7, 6]);
    expect(state()['used'], [0, 0]);
    permissions(1);
    await tap(find.byTooltip('واگرد'));
    permissions(0);
    expect(state()['used'], [1, 0]);
    await tap(find.byTooltip('انجام دوباره'));
    permissions(1);
    expect(state()['scores'], [7, 6]);
    expect(state()['used'], [0, 0]);
  });

  testWidgets(
    'Android tournament setup, defaults, overrides and team finances',
    (t) async {
      final db = Store(NativeDatabase.memory());
      addTearDown(db.close);
      final desk = Desk(db);
      for (final n in ['شاهین', 'آذر', 'پارس', 'باران', 'کاوه', 'کارون']) {
        await db.apply({
          'id': n,
          'name': n,
          'op': 'team',
          'roster': [],
          'time': 1,
        });
      }
      await desk.load();
      final key = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: ProviderScope(
            overrides: [arena.overrideWith((_) => desk)],
            child: const ArenaApp(),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> shot(String name) async {
        await t.pumpAndSettle();
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        await File(
          '${Directory.systemTemp.path}/arena-$name.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
      }

      Finder by(String k) => find.byKey(ValueKey(k));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('مدیریت تورنومنت'));
      await tap(find.text('تورنومنت جدید'));
      await t.enterText(find.byType(TextFormField).first, 'جام ستارگان');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await shot('setup');
      await tap(by('default-2'));
      await t.enterText(by('team-names'), 'عقاب');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      for (final name in ['آذر', 'پارس', 'باران']) {
        await tap(by('saved-$name'));
      }
      await tap(by('account-0-4'));
      await tap(by('account-1-1'));
      await tap(by('default-1'));
      await tap(by('default-2'));
      await t.ensureVisible(by('default-2'));
      await shot('teams');
      await t.enterText(by('fee'), '500000');
      await t.enterText(by('percent'), '15');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.ensureVisible(by('fee'));
      await shot('finance');
      expect(find.text('۱٬۷۰۰٬۰۰۰ تومان'), findsOneWidget);
      await tap(find.text('قرعه‌کشی و ساخت جدول'));
      if (find.text('تأیید').evaluate().isNotEmpty) {
        await tap(find.text('تأیید'));
      }
      final cup = Cup(desk.cups.values.single);
      expect(cup.counts, [4, 1, 2, 2]);
      expect(cup.data['money']['total'], 2000000);
    },
  );
}
