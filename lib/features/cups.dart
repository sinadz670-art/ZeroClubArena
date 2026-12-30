import 'accounts.dart';
import 'registration.dart';
import '../core/ui.dart';
import 'history.dart';
import 'viewer.dart';
import 'reports.dart';

class Cups extends ConsumerWidget {
  const Cups({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(arena).cups.entries;
    return page(
      'مدیریت تورنومنت',
      [
        if (entries.isEmpty) heading('هنوز تورنومنتی ثبت نشده است'),
        for (final c in entries) ...[
          cupTile(context, c.key, c.value),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () async {
                final title = c.value['title'];
                if (await confirm(
                  context,
                  'حذف تورنومنت «$title»؟',
                  'جدول، مسابقات، نتایج و سوابق مالی این تورنومنت برای همیشه حذف می‌شوند. این کار قابل بازگشت نیست.',
                )) {
                  if (await ref.read(arena).send(c.key, 'deleteCup', {
                    'title': title,
                  })) {
                    toast('تورنومنت حذف شد');
                  }
                }
              },
              icon: const Icon(Icons.delete_outline, color: red),
              label: Text('حذف تورنومنت', style: style(13, red)),
            ),
          ),
        ],
      ],
      bottom: action(
        'تورنومنت جدید',
        Icons.add,
        () => context.push('/setup/cup'),
      ),
    );
  }
}

class CupPage extends ConsumerStatefulWidget {
  final String id;
  const CupPage(this.id, {super.key});
  @override
  ConsumerState<CupPage> createState() => _CupPage();
}

class _CupPage extends ConsumerState<CupPage> {
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(arena);
    final c = Cup(d.cups[widget.id]!);
    final state = c.data;
    final money = financial(c);
    return page(
      state['title'],
      [
        Text(
          fa(
            "${mode(state['shah'])}   /   ${state['date']}   /   هدف ${state['target']}",
          ),
          style: style(14, dim),
        ),
        if (state['champ'] != null)
          tile(
            'قهرمان • ${state['names'][state['champ']]}',
            Icons.emoji_events,
            null,
            color: gold,
            note: 'جایزه ${amount(state['money']['prize'])} تومان',
          ),
        gap,
        SizedBox(
          height: MediaQuery.sizeOf(context).height * .68,
          child: box(BracketView(widget.id), pad: 0),
        ),
        gap,
        tile(
          'اصلاح نتایج',
          Icons.edit_note,
          () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => Corrections(widget.id)),
          ),
        ),
        if (!c.knockout && state['champ'] == null)
          tile(
            'تبدیل به نسخه حذفی',
            Icons.copy_all,
            () => redraw(context, d, widget.id, c, convert: true),
            note: 'قرعه قدیمی • نسخه اصلی حفظ می‌شود',
          )
        else if (!c.started &&
            !d.matches.values.any((m) => m['cup'] == widget.id))
          tile(
            'تغییر حساب‌ها و قرعه‌کشی مجدد',
            Icons.shuffle,
            () => redraw(context, d, widget.id, c),
            note: 'فقط پیش از ثبت نتیجه',
          ),
        heading('گزارش مالی • تومان'),
        for (final r in money)
          tile(
            r.first,
            Icons.payments_outlined,
            null,
            end: Text(amount(r.last), style: style(15, green)),
          ),
        tile(
          'گزارش مالی مستقل',
          Icons.file_download_outlined,
          () => exportReport(
            context,
            "گزارش مالی • ${state['title']} (تومان)",
            money,
          ),
        ),
        Text('بذر قرعه‌کشی  ${state['seed']}', style: style(13, dim)),
      ],
      actions: [
        IconButton(
          tooltip: 'خروجی جدول و گزارش',
          onPressed: () => exportReport(context, state['title'], [
            ['مبالغ به تومان', mode(state['shah'])],
            ...money,
            ['تاریخ', state['date']],
            ['بذر', state['seed']],
            if (state['champ'] != null)
              ['قهرمان', state['names'][state['champ']]],
            for (final g in c.games)
              [
                g['b'] == -1 ? 'فینال' : 'حساب ${g['b'] + 1}',
                'دور ${g['r']}',
                [
                  for (final e in g['p']) e == null ? 'در انتظار' : c.label(e),
                ].join(' / '),
                g['p'].length == 1
                    ? (g['autoQualify'] == true ? 'صعود خودکار' : 'استراحت')
                    : g['win'] == null
                    ? 'در انتظار'
                    : g['scores'].join(' – '),
                if (g['win'] != null) c.name(g['win']),
              ],
          ]),
          icon: const Icon(Icons.ios_share),
        ),
      ],
    );
  }
}

List<List<dynamic>> financial(Cup c) {
  final m = c.data['money'];
  return [
    ['تیم واقعی', m['teams']],
    ['حساب رقابتی', m['entries']],
    ['ورودی هر تیم', m['fee']],
    ['کل ورودی', m['total']],
    ['سهم برگزارکننده (${m['percent']}٪)', m['cut']],
    ['جایزه قهرمان', m['prize']],
  ];
}

class Corrections extends ConsumerStatefulWidget {
  final String id;
  const Corrections(this.id, {super.key});
  @override
  ConsumerState<Corrections> createState() => _Corrections();
}

class _Corrections extends ConsumerState<Corrections> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final desk = ref.watch(arena), cup = Cup(desk.cups[widget.id]!);
    final completed = cup.games
        .where(
          (g) =>
              g['win'] != null &&
              cup.ready(g) &&
              fixtureTitle(
                cup,
                g,
              ).toLowerCase().contains(fa(query.toLowerCase())),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('اصلاح نتایج')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              field(
                'جستجوی تیم یا شماره بازی',
                query,
                (v) => setState(() => query = v.trim()),
              ),
              if (completed.isEmpty) heading('نتیجه‌ای پیدا نشد'),
              Expanded(
                child: ListView.builder(
                  itemCount: completed.length,
                  itemBuilder: (_, i) {
                    final Json game = completed[i];
                    return tile(
                      fixtureTitle(cup, game),
                      Icons.edit_outlined,
                      () => resultDialog(
                        context,
                        desk,
                        widget.id,
                        cup,
                        game['id'],
                      ),
                      note: 'برنده • ${cup.label(game['win'])}',
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
