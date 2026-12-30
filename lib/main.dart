import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'core/ui.dart';
import 'core/database/store.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Vazirmatn',
    ], await rootBundle.loadString('assets/OFL.txt'));
  });
  final path = await getApplicationSupportDirectory();
  final db = Store(
    NativeDatabase.createInBackground(File('${path.path}/arena.db')),
  );
  final desk = Desk(db);
  await desk.load();
  runApp(
    ProviderScope(
      overrides: [arena.overrideWith((ref) => desk)],
      child: const ArenaApp(),
    ),
  );
}
