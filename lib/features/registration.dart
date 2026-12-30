import '../core/ui.dart';
import '../engines/results.dart';

String fixtureTitle(Cup c, Json g) => fa(
  "بازی ${g['id'] + 1} • ${g['b'] == -1 ? 'قهرمانی' : 'شاخه ${g['b'] + 1}'} • ${[for (final e in g['p']) e == null ? '…' : c.name(e)].join(' / ')}",
);

Future<int?> resultDialog(
  BuildContext context,
  Desk desk,
  String id,
  Cup cup,
  int index,
) async {
  final Json g = cup.games[index];
  if (!cup.ready(g)) return null;
  final seats = List<int>.from(g['p']);
  final existing = g['win'] != null;
  int? choice = existing ? seats.indexOf(g['win']) : null;
  final inputs = List.generate(
    seats.length,
    (i) => (g['scores'] ?? []).isEmpty ? '' : '${g['scores'][i]}',
  );
  String? error;
  bool saving = false;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        Future<void> submit() async {
          if (choice == null || saving) return;
          final scores = inputs.every((v) => v.isEmpty)
              ? <int>[]
              : inputs.map(number).toList();
          if (scores.any((v) => v < 0 || v > 999999)) {
            refresh(() => error = 'همه امتیازها را کامل کنید یا خالی بگذارید');
            return;
          }
          final change = register(cup, index, choice!, scores);
          if (existing) {
            final warning = change.affected.isEmpty
                ? 'نتیجه ثبت‌شده جایگزین می‌شود.'
                : [
                    'مسیر صعود دوباره محاسبه می‌شود. ${fa(change.invalidated)} نتیجه وابسته حذف می‌شود. بازی‌های تحت تأثیر',
                    if (change.cup.data['heldLeague'] != null)
                      'نتایج مستقل لیگ در صورت برگزاری دوباره لیگ با همان دو حساب حفظ می‌شوند.',
                    for (final affected in change.affected)
                      '• ${fixtureTitle(cup, affected)}',
                  ].join('\n');
            if (!await confirm(ctx, 'تأیید اصلاح نتیجه', warning) ||
                !ctx.mounted) {
              return;
            }
          }
          refresh(() => saving = true);
          final ok = await desk.send(id, 'result', {
            'revision': cup.data['revision'] ?? 0,
            'game': index,
            'side': choice,
            'scores': scores,
            'confirm': existing,
          });
          if (!ctx.mounted) return;
          if (ok) {
            Navigator.pop(ctx, index);
          } else {
            refresh(() => saving = false);
          }
        }

        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          title: Text(
            existing
                ? 'اصلاح نتیجه'
                : g['duel']
                ? 'نتیجه دوئل'
                : MediaQuery.sizeOf(ctx).height < 480
                ? 'انتخاب برنده • امتیاز اختیاری'
                : 'انتخاب برنده',
            style: style(MediaQuery.sizeOf(ctx).height < 480 ? 16 : 20),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    seats.map(cup.name).join('   —   '),
                    style: style(15, dim),
                  ),
                  gap,
                  for (final (i, entry) in seats.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OutlinedButton.icon(
                        key: ValueKey('winner-$i'),
                        onPressed: saving
                            ? null
                            : () => refresh(() => choice = i),
                        style: OutlinedButton.styleFrom(
                          alignment: Alignment.centerRight,
                          foregroundColor: choice == i ? green : cream,
                          backgroundColor: choice == i
                              ? green.withValues(alpha: .1)
                              : ink,
                          minimumSize: const Size(48, 54),
                          side: BorderSide(color: choice == i ? green : edge),
                        ),
                        icon: Icon(
                          choice == i
                              ? Icons.check_circle
                              : Icons.circle_outlined,
                        ),
                        label: Text('${cup.name(entry)} برنده شد'),
                      ),
                    ),
                  heading('امتیاز نهایی • اختیاری'),
                  for (int i = 0; i < seats.length; i += 2)
                    Row(
                      children: [
                        for (int j = i; j < i + 2 && j < seats.length; j++) ...[
                          if (j > i) gap,
                          Expanded(
                            child: field(
                              cup.name(seats[j]),
                              inputs[j],
                              (v) => inputs[j] = v.trim(),
                              numeric: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                  if (error != null) Text(error!, style: style(13, red)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('انصراف'),
            ),
            action(
              'ثبت نتیجه',
              Icons.check,
              choice == null || saving ? null : submit,
            ),
          ],
        );
      },
    ),
  );
}
