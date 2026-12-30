import 'dart:io';
import 'dart:ui' as ui;
import 'package:arena/core/ui.dart';
import 'package:arena/core/database/store.dart';
import 'package:arena/app.dart';
import 'package:arena/features/bracket.dart';
import 'package:arena/features/export_tree.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'organizer_test.dart' show options, qualified;
import 'storage_test.dart' show cmd;

const output = 'dist/1.0.4';
final save = Platform.environment.containsKey('ARENA_CAPTURE');
Future<void> fonts() async {
  for (final pair in [
    ('Vazirmatn', 'assets/Vazirmatn.ttf'),
    ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    (
      'packages/font_awesome_flutter/FontAwesomeBrands',
      'packages/font_awesome_flutter/lib/fonts/Font-Awesome-7-Brands-Regular-400.otf',
    ),
  ]) {
    await (FontLoader(pair.$1)..addFont(rootBundle.load(pair.$2))).load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'organizer management, interactive fit, zoom, full-screen winner and knockout overview',
    (t) async {
      final db = Store(NativeDatabase.memory());
      final desk = Desk(db);
      final key = GlobalKey();
      final two = qualified([0, 1], n: 4)..data['title'] = 'جام دوستانه کارون';
      final four = qualified([0, 1, 2, 3], previous: false)
        ..finish(28, 0, [11, 4])
        ..finish(29, 1, [6, 11]);
      await t.runAsync(() async {
        await fonts();
        await db.apply(cmd('four', 'cup', {'config': options(4)}));
        await db.apply(
          cmd('two', 'cup', {
            'config': options(2, n: 4, title: two.data['title']),
          }),
        );
        for (final (id, cup) in [('two', two), ('four', four)]) {
          var revision = 0;
          for (final g in cup.games) {
            if (g['win'] == null || g['p'].length < 2) {
              continue;
            }
            await db.apply(
              cmd(id, 'result', {
                'game': g['id'],
                'revision': revision++,
                'scores': g['scores'],
                'side': g['p'].indexOf(g['win']),
              }),
            );
          }
        }
        await desk.load();
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(412, 865);
      addTearDown(t.view.reset);
      addTearDown(db.close);
      Future<void> shoot(String id, {double scale = 2}) async {
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (!save) {
          return;
        }
        await t.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: scale);
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          File(
            '$output/screenshots/$id.png',
          ).writeAsBytesSync(bytes!.buffer.asUint8List());
        });
      }

      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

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
      await t.drag(find.byType(ListView).first, const Offset(0, -900));
      await shoot('07-dashboard');
      expect(find.text('@dawudisin'), findsOneWidget);
      await tap(find.text('مدیریت تورنومنت'));
      await shoot('01-management');
      expect(find.text('حذف تورنومنت'), findsNWidgets(2));
      await tap(find.text('حذف تورنومنت').first);
      expect(find.textContaining('جام دوستانه کارون').last, findsOneWidget);
      await tap(find.text('انصراف'));
      await tap(find.text(two.data['title']));
      t.view.physicalSize = const Size(800, 890);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('نمایش کل جدول'));
      await shoot('02-two-accounts');
      await tap(find.text('نمایش تمام‌صفحه'));
      expect(find.text('خروجی برکت'), findsOneWidget);
      t.view.physicalSize = const Size(1190, 760);
      await t.pumpAndSettle();
      await tap(find.byTooltip('نمایش کل جدول'));
      await shoot('04-landscape', scale: 1.5);
      final canvas = find.byKey(const ValueKey('unified-tree')).last;
      final viewer = t.widget<InteractiveViewer>(canvas);
      final transform = viewer.transformationController!;
      final tree = Tree(Cup(desk.cups['two']!), {});
      final id = two.finals.single['id'];
      final point =
          t.getTopLeft(canvas) +
          MatrixUtils.transformPoint(transform.value, tree.rects[id]!.center);
      final scale = transform.value.getMaxScaleOnAxis();
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 80));
      await t.tapAt(point);
      await t.pumpAndSettle();
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(scale));
      await tap(find.byTooltip('نمایش کل جدول'));
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      await tap(find.byKey(const ValueKey('winner-0')));
      await shoot('05-result-dialog', scale: 1.5);
      await t.tap(find.text('ثبت نتیجه'));
      await t.pumpAndSettle();
      expect(desk.cups['two']!['champ'], isNotNull);
      expect(find.byTooltip('خروج از تمام‌صفحه'), findsOneWidget);
      expect(desk.matches, isEmpty);
      await tap(find.byTooltip('خروج از تمام‌صفحه'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(find.text(four.data['title']));
      await tap(find.text('نمایش تمام‌صفحه'));
      t.view.physicalSize = const Size(1690, 1790);
      await t.pumpAndSettle();
      await tap(find.byTooltip('نمایش کل جدول'));
      await shoot('03-four-accounts', scale: 1);
      t.view.physicalSize = const Size(750, 335);
      await t.pumpAndSettle();
      await tap(find.text('خروجی برکت'));
      expect(find.text('ذخیره PDF'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(find.byTooltip('خروج از تمام‌صفحه'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(360, 780);
      await t.pumpAndSettle();
      await tap(find.text('حذف تورنومنت').last);
      await tap(find.text('تأیید'));
      expect(desk.cups.keys, ['two']);
      expect(find.text('حذف تورنومنت'), findsOneWidget);
      expect(find.text(four.data['title']), findsNothing);
    },
  );
  testWidgets('full off-screen four-account PNG and all PDF strips', (t) async {
    final tree = Tree(
      qualified([0, 1, 2, 3], previous: false)
        ..finish(28, 0, [11, 4])
        ..finish(29, 1, [6, 11]),
      {},
    );
    await t.runAsync(() async {
      await fonts();
      final png = await bracketBytes(tree, 'png');
      final pdf = await bracketBytes(tree, 'pdf');
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      expect(frame.image.width, tree.size.width * 2);
      expect(frame.image.height, tree.size.height * 2);
      frame.image.dispose();
      codec.dispose();
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final structure = String.fromCharCodes(pdf);
      expect(
        RegExp(r'/Subtype\s*/Image').allMatches(structure).length,
        greaterThanOrEqualTo((tree.size.height * 2 / 768).ceil()),
      );
      if (save) {
        File('$output/bracket.png').writeAsBytesSync(png);
        File('$output/screenshots/06-export.png').writeAsBytesSync(png);
        File('$output/bracket.pdf').writeAsBytesSync(pdf);
      }
    });
  }, timeout: const Timeout(Duration(minutes: 4)));
}
