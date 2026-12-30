import 'dart:io';
import 'dart:ui' as ui;
import 'package:arena/core/ui.dart' hide action;
import 'package:arena/core/database/store.dart';
import 'package:arena/app.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'organizer_ui_test.dart' show save, output, fonts;
import 'organizer_test.dart' show options;
import 'storage_test.dart' show cmd, config;
import 'update103_test.dart' show fund, action;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final view in ['accounts', 'effects', 'progress']) {
    testWidgets('Persian $view controls, selection and live updates', (
      t,
    ) async {
      final db = Store(NativeDatabase.memory());
      final desk = Desk(db);
      final key = GlobalKey();
      const names = [
        'آذر',
        'ستاره',
        'شاهین',
        'پارس',
        'کارون',
        'عقاب',
        'رعد',
        'باران',
        'سپهر',
        'شهاب',
        'دماوند',
        'دریا',
        'زاگرس',
        'آفتاب',
        'الوند',
      ];
      await t.runAsync(() async {
        await fonts();
        if (view == 'accounts') {
          for (final name in names) {
            await db.apply(cmd(name, 'team', {'name': name, 'roster': []}));
          }
        } else if (view == 'effects') {
          await db.apply(
            cmd('m', 'new', {
              'config': {...config, 'target': 21, 'shah': true},
            }),
          );
          await fund(db, 5);
          await action(db, 'use', 0, card: 'شاه کش');
          await action(db, 'resolve', 0);
          await action(db, 'use', 1, card: 'صندوقی');
          await action(db, 'resolve', 1);
          await action(db, 'hand', 0);
        } else {
          await db.apply(
            cmd('c', 'cup', {
              'config': {...options(1, n: 8), 'names': names.take(8).toList()},
            }),
          );
          for (int i = 0; i < 3; i++) {
            await db.apply(
              cmd('c', 'result', {
                'revision': i,
                'game': i,
                'scores': [11, 6 + i],
                'side': 0,
              }),
            );
          }
        }
        await desk.load();
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(440, 1050);
      addTearDown(t.view.reset);
      addTearDown(db.close);
      Future<void> shoot(String name) async {
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (!save) return;
        await t.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 1.5);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          File(
            '$output/screenshots/$name.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      Future<void> tap(Finder f) async {
        if (f.hitTestable().evaluate().isEmpty) {
          await t.ensureVisible(f);
          await t.pumpAndSettle();
        }
        await t.tap(f);
        await t.pumpAndSettle();
      }

      Finder by(String name) => find.byKey(ValueKey(name));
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
      if (view == 'effects') {
        await tap(find.text('الف • ب'));
        expect(t.widget<TextButton>(by('effect-1')).enabled, false);
        await t.runAsync(() async {
          await fund(db, 1);
          await desk.load();
        });
        await t.pumpAndSettle();
        expect(t.widget<TextButton>(by('effect-1')).enabled, true);
        await shoot('09-persistent-effects');
        await tap(by('effect-2'));
        await tap(find.text('تأیید'));
        expect(by('effect-2'), findsNothing);
        expect(by('effect-1'), findsOneWidget);
      } else {
        await tap(find.text('مدیریت تورنومنت'));
        if (view == 'progress') {
          await tap(find.text('جام زمستان زیرو کلاب'));
          await tap(find.text('نمایش تمام‌صفحه'));
          t.view.physicalSize = const Size(1150, 660);
          await t.pumpAndSettle();
          await tap(find.byTooltip('نمایش کل جدول'));
          await shoot('10-live-bracket');
          await tap(find.byTooltip('خروج از تمام‌صفحه'));
          t.view.physicalSize = const Size(412, 795);
          await t.pumpAndSettle();
          await tap(find.text('اصلاح نتایج'));
          expect(find.textContaining('برنده •'), findsNWidgets(3));
          await shoot('11-corrections');
          await t.enterText(find.byType(TextFormField).first, 'ناموجود');
          await t.pumpAndSettle();
          expect(find.text('نتیجه‌ای پیدا نشد'), findsOneWidget);
        } else {
          await tap(find.text('تورنومنت جدید'));
          final field = by('team-names');
          await t.enterText(field, 'نخل\nبامداد\nسپید\nتندر\nشبنم');
          await t.pumpAndSettle();
          ScrollController scroll() =>
              t.widget<ListView>(by('accounts-list')).controller!;
          expect(scroll().offset, 58);
          for (final name in desk.teams.keys.take(3)) {
            final chip = by('saved-$name');
            await tap(chip);
            final current = t.widget<FilterChip>(chip);
            expect(current.selected, true);
            expect(current.showCheckmark, true);
            expect(current.selectedColor, green);
          }
          expect(scroll().offset, 232);
          for (final i in [4, 5, 7]) {
            await tap(
              by(
                'account-$i-${i == 4
                    ? 4
                    : i == 5
                    ? 2
                    : 4}',
              ),
            );
            expect(scroll().offset, 232);
          }
          expect(find.text(fa('8 تیم انتخاب شده')), findsOneWidget);
          await shoot('08-mixed-accounts');
          await t.drag(by('accounts-list'), const Offset(0, 220));
          await t.pumpAndSettle();
          expect(scroll().offset, lessThan(232));
          final first = by('saved-${desk.teams.keys.first}');
          await tap(first);
          expect(t.widget<FilterChip>(first).selected, false);
          expect(by('selected-7'), findsNothing);
        }
      }
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    });
  }
}
