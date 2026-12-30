import 'ui.dart';

class Crown extends StatelessWidget {
  final double size;
  const Crown(this.size, {super.key});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: const _Crown());
}

class _Crown extends CustomPainter {
  const _Crown();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 80);
    final pen = Paint()
      ..color = gold
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..moveTo(7, 24)
      ..lineTo(27, 38)
      ..lineTo(40, 13)
      ..lineTo(53, 38)
      ..lineTo(73, 24)
      ..lineTo(65, 58)
      ..lineTo(15, 58)
      ..close();
    c.drawPath(path, pen);
    c.drawLine(const Offset(17, 66), const Offset(63, 66), pen);
    for (final p in [
      const Offset(7, 22),
      const Offset(40, 12),
      const Offset(73, 22),
    ]) {
      c.drawCircle(p, 4, pen);
    }
    c.drawPath(
      Path()
        ..moveTo(40, 34)
        ..lineTo(46, 43)
        ..lineTo(40, 52)
        ..lineTo(34, 43)
        ..close(),
      pen..color = ink,
    );
  }

  @override
  bool shouldRepaint(_Crown old) => false;
}

const symbols = <String, IconData>{
  'چشم تو چشم': Icons.visibility,
  'شاه کش': Icons.bolt,
  'ناز شصت': Icons.thumb_up,
  'خالی بازی': Icons.back_hand,
  'صندوقی': Icons.inventory_2,
  'بختک': Icons.dark_mode,
  'تفتیش': Icons.search,
  'سنگ مفت گنجشک مفت': Icons.flight,
  'یک تیر و دو نشان': Icons.gps_fixed,
  resetCard: Icons.autorenew,
  'گوی بزرگ': Icons.circle,
  'آنتن': Icons.cell_tower,
  'حذف یک دست': Icons.do_not_touch,
  'گوی صدا دار': Icons.volume_up,
  'دوئل': Icons.compare_arrows,
};

class PlayCard extends StatelessWidget {
  final String name, cost;
  final String? detail;
  final VoidCallback? onTap;
  const PlayCard(this.name, this.cost, this.detail, this.onTap, {super.key});
  @override
  Widget build(BuildContext context) {
    final tint = onTap == null
        ? dim
        : prices.containsKey(name)
        ? gold
        : green;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: tint.withValues(alpha: onTap == null ? 0.035 : 0.105),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: tint.withValues(alpha: .32)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Transform.rotate(
                  angle: -.14,
                  child: Container(
                    width: 40,
                    height: 53,
                    decoration: BoxDecoration(
                      color: tint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      symbols[name] ?? Icons.style_rounded,
                      color: ink,
                    ),
                  ),
                ),
                gap,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: style(16, onTap == null ? dim : cream)),
                      if (detail?.isNotEmpty == true) Text(detail!),
                    ],
                  ),
                ),
                gap,
                Text(cost, style: style(16, tint)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
