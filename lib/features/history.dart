import 'dart:convert';
import '../core/ui.dart';
import 'reports.dart';

Widget matchTile(BuildContext context, String id, Json row) {
  final Json s = row['s'];
  return tile(
    s['names'].join(' • '),
    s.closed ? Icons.flag_outlined : Icons.play_circle_outline,
    row['cup'] == null
        ? () => context.push('/match/$id')
        : () => audit(
            context,
            ProviderScope.containerOf(context).read(arena),
            id,
          ),
    note: fa("${mode(s.shah)}  /  ${status(s)}  /  ${dateOf(row['at_ms'])}"),
    end: Text(
      fa((s['duel'] ? Duel.read(s).hits : s['scores']).join(' – ')),
      textDirection: TextDirection.rtl,
      style: style(17, green),
    ),
  );
}

String status(Json s) => s['abandoned']
    ? 'رها شده'
    : s.closed
    ? 'پایان‌یافته'
    : 'ناتمام';
Widget cupTile(BuildContext context, String id, Json s) => tile(
  s['title'],
  Icons.emoji_events_outlined,
  () => context.push('/cup/$id'),
  note:
      '${mode(s.shah)} • ${s['champ'] == null ? 'در جریان' : 'قهرمان ${s['names'][s['champ']]}'} • ${fa(s['date'])}',
  color: gold,
);

class History extends ConsumerStatefulWidget {
  const History({super.key});
  @override
  ConsumerState<History> createState() => _History();
}

class _History extends ConsumerState<History> {
  String query = '', filter = 'همه';
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(arena);
    return page('تاریخچه مسابقات', [
      field(
        'جستجوی تیم یا تورنومنت',
        query,
        (v) => setState(() => query = v.trim()),
      ),
      Wrap(
        spacing: 6,
        children: [
          for (final f in [
            'همه',
            'ناتمام',
            'پایان‌یافته',
            'رها شده',
            'تورنومنت',
            'شاه‌گل',
            'گل یا پوچ',
          ])
            ChoiceChip(
              label: Text(f),
              selected: f == filter,
              onSelected: (_) => setState(() => filter = f),
            ),
        ],
      ),
      gap,
      for (final c in d.cups.entries)
        if (['همه', 'تورنومنت', mode(c.value['shah'])].contains(filter) &&
            '${c.value['title']} ${c.value['names']}'.contains(query))
          cupTile(context, c.key, c.value),
      for (final m in d.matches.entries)
        if ([
              'همه',
              status(m.value['s']),
              mode(m.value['s']['shah']),
            ].contains(filter) &&
            m.value['s']['names'].join(' ').contains(query))
          matchTile(context, m.key, m.value),
    ]);
  }
}

const labels = {
  'new': 'شروع مسابقه',
  'start': 'شروع زمان',
  'pause': 'توقف زمان',
  'reset': 'صفر شدن زمان',
  'role': 'تغییر صاحب گل',
  'blank': 'انتقال گل',
  'hand': 'نتیجه دست',
  'correct': 'اصلاح امتیاز',
  'use': 'مصرف کارت',
  'resolve': 'اجرای کارت',
  'dispel': 'رودست • لغو اثر',
  'raise': 'افزایش کیوب',
  'accept': 'پذیرش کیوب',
  'reject': 'رد کیوب',
  'hit': 'تلاش موفق',
  'miss': 'تلاش ناموفق',
  'undo': 'واگرد',
  'redo': 'انجام دوباره',
  'replay': 'بازی',
  'abandon': 'رها کردن',
};
int maxAward(Json s, Json old, int side) {
  final int delta = s['tokens'][side] - old['tokens'][side];
  return delta < 0 ? 0 : delta;
}

List<dynamic> eventLine(Json e) {
  final Json cmd = jsonDecode(e['command']), s = jsonDecode(e['result']);
  final side = cmd['side'], op = e['kind'];
  final Json? old = jsonDecode(e['previous']);
  return [
    DateTime.fromMillisecondsSinceEpoch(e['at_ms']).toString().substring(0, 19),
    labels[op] ?? op,
    if (side != null &&
        !['undo', 'redo', 'start', 'pause', 'reset', 'abandon'].contains(op))
      s['names'][side],
    if (op == 'raise') ...[
      cmd['value'],
      'ژتون دریافتی ${maxAward(s, old!, side)}',
    ],
    if (op == 'dispel') ...[
      cmd['card'],
      'اثر ${cmd['value']}',
      'هزینه ${old!['tokens'][side] - s['tokens'][side]} ژتون',
    ],
    if (op == 'use') cmd['card'],
    if (cmd['card'] == counter) 'لغو ${old?['pending']['card']}',
    'امتیاز ${s['scores'].join(' – ')}',
    if (s.shah) 'ژتون ${s['tokens'].join(' – ')}',
    if (s['duel']) 'دوئل ${Duel.read(s).hits.join(' – ')}',
    if (s['winner'] != null) 'برنده ${s['names'][s['winner']]}',
  ];
}

Future<void> audit(BuildContext context, Desk d, String id) async {
  final lines = (await d.store.history(id)).map(eventLine).toList();
  if (!context.mounted) return;
  final title = d.matches[id]!['s']['names'].join(' • ');
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .84,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.all(16),
        children: [
          heading(title),
          action(
            'خروجی گزارش',
            Icons.ios_share,
            () => exportReport(ctx, title, lines.reversed.toList()),
          ),
          gap,
          for (final row in lines)
            tile(
              fa(row.skip(1).join(' • ')),
              Icons.schedule,
              null,
              note: fa(row.first),
            ),
        ],
      ),
    ),
  );
}
