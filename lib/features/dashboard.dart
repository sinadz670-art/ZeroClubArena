import 'social.dart';
import '../core/marks.dart';
import '../core/ui.dart';
import 'history.dart';

class Dashboard extends ConsumerWidget {
  const Dashboard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final desk = ref.watch(arena);
    final open = desk.matches.entries.where(
      (r) => r.value['cup'] == null && !(r.value['s'] as Json).closed,
    );
    final cups = desk.cups.entries.where((r) => r.value['champ'] == null);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Image.asset(
                        'assets/brand.png',
                        width: 82,
                        height: 76,
                        fit: BoxFit.cover,
                      ),
                    ),
                    gap,
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'ZERO CLUB',
                            style: style(
                              18,
                            ).copyWith(letterSpacing: 1.4, height: 1.1),
                          ),
                          Text(
                            'A R E N A',
                            style: style(13, green).copyWith(letterSpacing: 2),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: () => context.push('/manage/settings'),
                      tooltip: 'تنظیمات',
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
                if (open.isNotEmpty || cups.isNotEmpty) ...[
                  heading('ادامه رقابت'),
                  for (final r in open.take(2))
                    matchTile(context, r.key, r.value),
                  for (final c in cups.take(2))
                    cupTile(context, c.key, c.value),
                ],
                heading('شروع مسابقه'),
                for (final shah in [false, true]) ...[_Launch(shah), gap],
                heading('میز برگزارکننده'),
                tile(
                  'مدیریت تورنومنت',
                  Icons.account_tree_outlined,
                  () => context.push('/cups'),
                  note: 'قرعه‌کشی، جدول و جایزه',
                  color: gold,
                ),
                tile(
                  'تاریخچه مسابقات',
                  Icons.history_rounded,
                  () => context.push('/history'),
                ),
                tile(
                  'مدیریت تیم‌ها',
                  Icons.groups_2_outlined,
                  () => context.push('/manage/teams'),
                ),
                tile(
                  'پشتیبان‌گیری و بازیابی',
                  Icons.backup_outlined,
                  () => context.push('/manage/backup'),
                ),
                const Social(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Launch extends StatelessWidget {
  final bool shah;
  const _Launch(this.shah);
  @override
  Widget build(BuildContext context) {
    final color = shah ? gold : green;
    return Material(
      color: shah ? const Color(0xff292317) : const Color(0xff1d2917),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: color.withValues(alpha: .32)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/setup/${shah ? 'shah' : 'gol'}'),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned(
              left: -24,
              child: CustomPaint(
                size: const Size(168, 168),
                painter: _Orbit(color),
              ),
            ),
            Positioned(
              left: 20,
              child: Transform.rotate(
                angle: -.24,
                child: shah
                    ? const Crown(78)
                    : const Icon(
                        Icons.sports_mma_rounded,
                        size: 78,
                        color: green,
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(104, 21, 20, 19),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('داوری ${mode(shah)}', style: style(22, color)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Text('مسابقه جدید', style: style(14)),
                      gap,
                      Icon(Icons.arrow_forward_rounded, color: color, size: 20),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Orbit extends CustomPainter {
  final Color color;
  _Orbit(this.color);
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = color.withValues(alpha: .19)
      ..style = PaintingStyle.stroke;
    for (int i = 0; i < 8; i++) {
      c.drawCircle(s.center(Offset.zero), 50 + i * 6, p);
    }
  }

  @override
  bool shouldRepaint(_Orbit old) => old.color != color;
}
