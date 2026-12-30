import '../core/marks.dart';
import 'dart:async';
import 'dart:math';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../core/ui.dart';
import 'history.dart';

class Live extends ConsumerStatefulWidget {
  final String id;
  const Live(this.id, {super.key});
  @override
  ConsumerState<Live> createState() => _Live();
}

class _Live extends ConsumerState<Live> {
  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
  }

  @override
  void dispose() {
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  late Json s, row;
  late Desk desk;
  Future<void> send(
    String op, [
    int i = 0,
    int value = 0,
    String card = '',
  ]) async {
    final rev = row['revision'];
    if (['abandon', 'reset', 'correct', 'use'].contains(op) ||
        op == 'undo' && s.closed) {
      final title = switch (op) {
        'correct' => 'اصلاح امتیاز ${s['names'][i]} به ${fa(value)}؟',
        'reset' => 'صفر کردن زمان؟',
        'abandon' => 'ترک و بستن مسابقه؟',
        'use' => 'استفاده از $card برای ${s['names'][i]}؟',
        _ => 'بازگرداندن نتیجه؟',
      };
      if (!await confirm(
        context,
        title,
        op == 'use'
            ? s.shah
                  ? '${fa(s.price(i, card))} ژتون کسر می‌شود'
                  : (s['descriptions']?[card])
            : null,
      )) {
        return;
      }
    }
    await desk.send(widget.id, op, {
      'rev': rev,
      'side': i,
      'value': value,
      'card': card,
    });
  }

  Widget activeEffects() => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('اثرهای فعال', style: style(14, gold)),
          for (final effect in s.effects) effectRow(effect),
        ],
      ),
      pad: 10,
    ),
  );
  Widget effectRow(Json effect) {
    final int owner = effect['team'], side = 1 - owner;
    final String name = effect['card'];
    final cost = prices[name]! + 1;
    final enabled = s.balance(side) >= cost;
    return Row(
      children: [
        Icon(
          name == 'شاه کش'
              ? Icons.workspace_premium_outlined
              : Icons.inventory_2_outlined,
          color: owner == 0 ? green : cream,
          size: 20,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$name • ${fa(effect['id'])}',
                style: style(14, owner == 0 ? green : cream),
              ),
              Text(
                team(owner),
                style: style(12, dim),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        TextButton(
          key: ValueKey('effect-${effect['id']}'),
          onPressed: !enabled
              ? null
              : () async {
                  final rev = row['revision'];
                  if (await confirm(
                        context,
                        'رودست برای ${team(side)}؟',
                        '${fa(cost)} ژتون برای لغو $name شماره ${fa(effect['id'])} تیم ${team(owner)} کسر می‌شود.',
                      ) &&
                      mounted) {
                    await desk.send(widget.id, 'dispel', {
                      'rev': rev,
                      'value': effect['id'],
                      'card': name,
                      'side': side,
                    });
                  }
                },
          child: Text('رودست • ${fa(cost)} ژتون'),
        ),
      ],
    );
  }

  String team(int i) => s['names'][i];
  @override
  Widget build(BuildContext context) {
    desk = ref.watch(arena);
    row = desk.matches[widget.id]!;
    s = row['s'];
    final wide = MediaQuery.sizeOf(context).width >= 630;
    final timer = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'صفر کردن',
          onPressed: s.closed ? null : () => send('reset'),
          icon: const Icon(Icons.refresh),
        ),
        Clock(s),
        IconButton(
          tooltip: 'زمان‌سنج',
          onPressed: s.closed
              ? null
              : () => send(s['since'] == null ? 'start' : 'pause'),
          icon: Icon(
            s['since'] == null
                ? Icons.play_circle_fill
                : Icons.pause_circle_filled,
            color: green,
            size: 31,
          ),
        ),
        Flexible(
          child: Text(
            fa("دست ${s['hand']}  /  هدف ${s['target']}"),
            style: style(13, dim),
          ),
        ),
      ],
    );
    final board = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: teamPanel(0, wide)),
        gap,
        Expanded(child: teamPanel(1, wide)),
      ],
    );
    final controls = <Widget>[
      if (s.shah && s.effects.isNotEmpty) activeEffects(),
      if (s.closed) ...[
        box(
          Column(
            children: [
              Icon(
                s['abandoned'] ? Icons.stop_circle : Icons.emoji_events,
                color: gold,
                size: 44,
              ),
              Text(
                s['abandoned']
                    ? 'مسابقه رها شد'
                    : 'برنده • ${team(s['winner'])}',
                style: style(22, gold),
              ),
              if (row['cup'] != null)
                TextButton(
                  onPressed: () => context.pop(),
                  child: const Text('بازگشت'),
                ),
            ],
          ),
          line: gold,
        ),
        gap,
      ],
      if (!s.closed && !s['duel']) ...[
        if (s.shah && s['pending'] == null)
          cube()
        else if (!s.shah)
          tile(
            'پایان دست بدون امتیاز',
            Icons.swap_horiz,
            () => send('blank', 1 - s.holder),
            note: 'انتقال گل به ${team(1 - s.holder)}',
          ),
        if (wide && s['pending'] != null) pending(),
        if (s.free && s['cube'] == 1)
          tile(
            'تغییر صاحب گل',
            Icons.sync_alt,
            () => send('role', 1 - s.holder),
            note: 'بدون تغییر امتیاز یا پایان دست',
          ),
        if (row['cup'] == null)
          TextButton(
            onPressed: () => send('abandon'),
            child: const Text('رها کردن مسابقه', style: TextStyle(color: red)),
          ),
      ],
      if (!s['duel']) ...[
        heading('کارت‌های مصرف‌شده'),
        for (int i = 0; i < 2; i++)
          if (!s.shah) Text('${team(i)} • ${used(i)}'),
        if (s.shah) const Text('ریز خریدها و رودست‌ها در گزارش رویدادها'),
      ],
      tile(
        'گزارش رویدادها',
        Icons.receipt_long,
        () => audit(context, desk, widget.id),
      ),
      for (final name in s['names'])
        if ((s['rosters']?[name] ?? []).isNotEmpty)
          Text('$name • ${s['rosters'][name].join('، ')}'),
    ];
    Widget scroll(List<Widget> content) => ListView(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 22),
      children: content,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(s['duel'] ? 'دوئل' : mode(s.shah)),
        actions: [
          IconButton(
            tooltip: 'واگرد',
            onPressed: row['head'] == null ? null : () => send('undo'),
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'انجام دوباره',
            onPressed: row['redo'] == '[]' ? null : () => send('redo'),
            icon: const Icon(Icons.redo),
          ),
          IconButton(
            tooltip: 'رویدادها',
            onPressed: () => audit(context, desk, widget.id),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: SafeArea(
        child: s['duel']
            ? scroll([timer, ...duel(), ...controls])
            : wide
            ? Row(
                children: [
                  Expanded(flex: 6, child: scroll([timer, board])),
                  Expanded(flex: 4, child: scroll(controls)),
                ],
              )
            : scroll([
                timer,
                if (s['pending'] != null) ...[pending(), gap],
                board,
                gap,
                ...controls,
              ]),
      ),
    );
  }

  String used(int i) {
    final names = [
      for (final String k in s['cards'].keys)
        if (s['cards'][k] > s['stock'][i][k])
          '$k × ${fa(s['cards'][k] - s['stock'][i][k])}',
    ];
    return names.isEmpty ? '—' : names.join('، ');
  }

  Widget teamPanel(int i, bool wide) {
    final int score = s['scores'][i];
    final crown = score == s.point;
    final color = crown
        ? gold
        : i == 0
        ? green
        : cream;
    final ready = !s.closed && s.free;
    final canCorrect = ready && s['cube'] == 1;
    final allowed = ready && (!s.finalHand || s.holderAtPoint);
    final showOutcome = s.finalHand || s.holderAtPoint;
    final left = max<int>(0, s.quota - (s['used'][i] as int));
    final stock = (s['stock'][i] as Map).values.fold<int>(
      0,
      (a, b) => a + b as int,
    );
    return box(
      Column(
        children: [
          Text(
            team(i),
            style: style(19),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(s.holder == i ? 'صاحب گل' : 'حدس‌زن', style: style(14, color)),
          if (s.high == s.point && !crown) const SizedBox(height: 28),
          if (crown)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Crown(28),
                Flexible(child: Text('شاه‌گل', style: style(14, gold))),
              ],
            ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: FittedBox(
              key: ValueKey(score),
              child: Text(
                fa(score),
                style: style(
                  wide ? 46 : 74,
                  color,
                  FontWeight.w900,
                ).copyWith(height: 1.35),
              ),
            ),
          ),
          if (!s.closed) ...[
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: allowed ? () => send('hand', i) : null,
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(48, 56),
                ),
                child: Text(
                  showOutcome
                      ? (s.holder == i ? 'حفظ گل' : 'پیدا کرد')
                      : fa('+ ${s['cube']}'),
                  textDirection: TextDirection.ltr,
                  style: style(showOutcome ? 16 : 26, allowed ? ink : dim),
                ),
              ),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: 'کاهش امتیاز',
                  onPressed: canCorrect && score > 0
                      ? () => send('correct', i, score - 1)
                      : null,
                  icon: const Icon(Icons.remove),
                ),
                IconButton(
                  tooltip: 'اصلاح امتیاز',
                  onPressed: canCorrect ? () => correct(i) : null,
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ],
            ),
            OutlinedButton(
              onPressed: s.canReplay(i) ? () => send('replay', i) : null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 48),
                padding: EdgeInsets.zero,
              ),
              child: Text(fa('بازی  $left / ${s.quota}')),
            ),
            if (s.shah)
              Text(
                fa("${s.balance(i)} / $tokenLimit ژتون"),
                style: style(15, gold),
              ),
            TextButton.icon(
              onPressed: s.free && (s.shah || stock > 0)
                  ? () => market(i)
                  : null,
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              icon: const Icon(Icons.style_outlined),
              label: Text(s.shah ? 'بازار کارت' : 'کارت • ${fa(stock)}'),
            ),
          ],
        ],
      ),
      pad: 8,
      line: crown ? gold : edge,
      color: crown ? const Color(0xff312714) : panel,
    );
  }

  Future<void> correct(int i) async {
    String v = '${s['scores'][i]}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('اصلاح • ${team(i)}'),
        content: field('امتیاز جدید', v, (s) => v = s, numeric: true),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ادامه'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) send('correct', i, number(v));
  }

  Widget cube() {
    if (s.finalHand) {
      return tile(
        'دست شاه‌گل',
        Icons.workspace_premium,
        null,
        color: gold,
        note: s['scores'][s.holder] != s.point
            ? 'داور باید صاحب گل یا امتیاز را اصلاح کند'
            : 'حفظ گل برای پیروزی • پیدا کردن برای دوئل',
      );
    }
    final i = s.proposer, n = s.nextCube, r = s.responder;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: box(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(fa('کیوب  × ${s['cube']}'), style: style(18, gold)),
            if (s.offer != 0) ...[
              Text('پیشنهاد ${fa(s.offer)} • پاسخ ${team(r)}'),
              gap,
              Row(
                children: [
                  Expanded(
                    child: action(
                      'پذیرش',
                      Icons.check,
                      () => send('accept', r),
                    ),
                  ),
                  gap,
                  Expanded(
                    child: action(
                      'رد',
                      Icons.close,
                      () => send('reject', r),
                      bg: red,
                    ),
                  ),
                ],
              ),
            ],
            if (n != 0 && s['cube'] == 1) ...[
              gap,
              action(
                'کیوب ${fa(n)} • ${team(i)}',
                Icons.casino_outlined,
                s.canRaise(i, n) ? () => send('raise', i, n) : null,
                bg: gold,
              ),
              if (s.high + n > s.point)
                const Text('پیشنهاد از مرز شاه‌گل عبور می‌کند'),
            ],
          ],
        ),
      ),
    );
  }

  Widget pending() {
    final p = s['pending'];
    final int i = p['team'], j = 1 - i;
    final cost = s.price(j, counter)!;
    return box(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("${p['card']} • ${team(i)}", style: style(17)),
          gap,
          action(
            'رودست ${team(j)} • ${fa(cost)}',
            Icons.reply,
            s.balance(j) >= cost ? () => send('use', j, 0, counter) : null,
            bg: gold,
          ),
          TextButton(
            onPressed: () => send('resolve', i),
            child: const Text('اجرای کارت و پایان فرصت پاسخ'),
          ),
        ],
      ),
      line: gold,
    );
  }

  Future<void> market(int i) async {
    final names = s.shah ? prices.keys : s['cards'].keys as Iterable<String>;
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          heading(team(i)),
          for (final name in names)
            Builder(
              builder: (_) {
                final enabled = s.shah
                    ? s.balance(i) >= prices[name]!
                    : s['stock'][i][name] > 0;
                return PlayCard(
                  name,
                  s.shah
                      ? '${fa(prices[name])} ژتون'
                      : fa("${s['stock'][i][name]} / ${s['cards'][name]}"),
                  s.shah ? null : s['descriptions']?[name],
                  enabled ? () => Navigator.pop(ctx, name) : null,
                );
              },
            ),
        ],
      ),
    );
    if (mounted && selected != null) send('use', i, 0, selected);
  }

  List<Widget> duel() {
    final d = Duel.read(s), h = Duel(s['names'].length, s['players']);
    final record = <String>[];
    for (final bool hit in s['attempts']) {
      record.add('${team(h.current)} • ${hit ? 'موفق' : 'ناموفق'}');
      h.play(h.current, hit);
    }
    return [
      heading(d.sudden ? 'دوئل • مرگ ناگهانی' : 'دوئل • ${fa(d.limit)} فرصت'),
      for (int i = 0; i < d.count; i++)
        tile(
          team(i),
          !s.closed && d.current == i
              ? Icons.play_circle
              : Icons.circle_outlined,
          null,
          note: fa('تلاش ${d.turns[i]} • باقی‌مانده ${d.remaining(i)}'),
          end: Text(fa(d.hits[i]), style: style(28, green)),
        ),
      if (!s.closed) ...[
        heading('${team(d.current)} • تلاش ${fa(d.turns[d.current] + 1)}'),
        Row(
          children: [
            Expanded(
              child: action('موفق', Icons.check, () => send('hit', d.current)),
            ),
            gap,
            Expanded(
              child: action(
                'ناموفق',
                Icons.close,
                () => send('miss', d.current),
                bg: red,
              ),
            ),
          ],
        ),
        gap,
      ],
      if (record.isNotEmpty) Text(record.reversed.join('   /   ')),
      gap,
    ];
  }
}

class Clock extends StatefulWidget {
  final Json state;
  const Clock(this.state, {super.key});
  @override
  State<Clock> createState() => _Clock();
}

class _Clock extends State<Clock> {
  late Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(milliseconds: 300), (_) {
      if (widget.state['since'] != null) setState(() {});
    });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.state.elapsedAt(now) ~/ 1000;
    return Text(
      fa(
        '${(t ~/ 60).toString().padLeft(2, '0')}:${(t % 60).toString().padLeft(2, '0')}',
      ),
      textDirection: TextDirection.ltr,
      style: style(
        21,
      ).copyWith(fontFeatures: [const FontFeature.tabularFigures()]),
    );
  }
}
