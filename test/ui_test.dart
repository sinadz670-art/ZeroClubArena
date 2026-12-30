import 'dart:io';
import 'dart:ui' as ui;
import 'package:arena/core/ui.dart';
import 'package:arena/core/database/store.dart';
import 'package:arena/app.dart';
import 'package:arena/features/reports.dart';
import 'package:arena/features/bracket.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:archive/archive.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('RTL dashboard, cards, compact and landscape scoring', (
    tester,
  ) async {
    final db = Store(NativeDatabase.memory());
    final desk = Desk(db);
    await tester.runAsync(() async {
      await (FontLoader(
        'Vazirmatn',
      )..addFont(rootBundle.load('assets/Vazirmatn.ttf'))).load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
      await db.apply({
        'id': 'match',
        'op': 'new',
        'time': 1,
        'config': {
          'names': ['عقاب', 'ستاره'],
          'players': 3,
          'shah': true,
          'auto': false,
          'cards': {},
          'target': 21,
        },
      });
      await desk.load();
    });
    final key = GlobalKey();
    Future<void> capture(String name) async {
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (!Platform.environment.containsKey('ARENA_CAPTURE')) return;
      await tester.runAsync(() async {
        final image =
            await (key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary)
                .toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('.tools/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    addTearDown(db.close);
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: [arena.overrideWith((_) => desk)],
          child: const ArenaApp(),
        ),
      ),
    );
    await capture('home');
    expect(
      Directionality.of(tester.element(find.text('داوری شاه‌گل'))),
      TextDirection.rtl,
    );
    await tester.tap(find.text('عقاب • ستاره'));
    await capture('referee');
    await tester.tap(find.text('بازار کارت').first);
    await tester.pumpAndSettle();
    expect(find.text('چشم تو چشم'), findsOneWidget);
    Navigator.of(tester.element(find.text('چشم تو چشم'))).pop();
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(320, 568);
    await capture('small');
    tester.view.physicalSize = const Size(740, 360);
    await capture('wide');
  });
  testWidgets('PNG, PDF, RTL XLSX exports and bracket drawing', (tester) async {
    final c = Cup.create({
      'names': ['الف', 'ب', 'ت', 'ث', 'د'],
      'lives': 4,
      'approved': true,
      'fee': 500,
      'percent': 20,
      'seed': 123,
    });
    final tree = Tree(c, {});
    const rows = [
      ['جایزه', 120],
    ];
    final xl = workbook(rows);
    final sheet = ZipDecoder()
        .decodeBytes(xl)
        .findFile('xl/worksheets/sheet1.xml');
    expect(sheet, isNotNull);
    await tester.runAsync(() async {
      final pdf = await report('pdf', 'جام', rows, tree: tree);
      final png = await report('png', 'جام', rows, tree: tree);
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      expect(png.take(4), [137, 80, 78, 71]);
      if (Platform.environment.containsKey('ARENA_CAPTURE')) {
        File('.tools/tree.png').writeAsBytesSync(png);
        File('.tools/sample.pdf').writeAsBytesSync(pdf);
        File('.tools/sample.xlsx').writeAsBytesSync(xl);
      }
    });
  });
}
