import 'core/ui.dart';
import 'features/dashboard.dart';
import 'features/setup.dart';
import 'features/live.dart';
import 'features/cups.dart';
import 'features/manage.dart';
import 'features/history.dart';

class ArenaApp extends StatefulWidget {
  const ArenaApp({super.key});
  @override
  State<ArenaApp> createState() => _App();
}

class _App extends State<ArenaApp> {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Dashboard()),
      GoRoute(
        path: '/setup/:kind',
        builder: (_, s) => Setup(s.pathParameters['kind']!),
      ),
      GoRoute(
        path: '/match/:id',
        builder: (_, s) => Live(s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/cup/:id',
        builder: (_, s) => CupPage(s.pathParameters['id']!),
      ),
      GoRoute(path: '/cups', builder: (_, _) => const Cups()),
      GoRoute(path: '/history', builder: (_, _) => const History()),
      GoRoute(
        path: '/manage/:kind',
        builder: (_, s) => Manage(s.pathParameters['kind']!),
      ),
    ],
  );
  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    routerConfig: router,
    scaffoldMessengerKey: messenger,
    title: 'ZERO CLUB Arena',
    locale: const Locale('fa'),
    supportedLocales: const [Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Vazirmatn',
      scaffoldBackgroundColor: ink,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: green,
            brightness: Brightness.dark,
          ).copyWith(
            primary: green,
            onPrimary: ink,
            surface: panel,
            onSurface: cream,
            error: red,
          ),
      appBarTheme: AppBarTheme(
        backgroundColor: ink,
        surfaceTintColor: ink,
        titleTextStyle: style(19).copyWith(fontFamily: 'Vazirmatn'),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    ),
  );
}
