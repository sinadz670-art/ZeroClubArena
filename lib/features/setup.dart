import 'accounts.dart';
import 'dart:math';
import '../core/ui.dart';
import 'manage.dart';

class Setup extends ConsumerStatefulWidget {
  final String kind;
  const Setup(this.kind, {super.key});
  @override
  ConsumerState<Setup> createState() => _Setup();
}

class _Setup extends ConsumerState<Setup> {
  bool get cup => widget.kind == 'cup';
  late bool shah = widget.kind == 'shah';
  late Json prefs = copy(ref.read(arena).prefs);
  late String players = '${prefs['players']}',
      target = shah ? '21' : '${prefs['target']}';
  late bool auto = prefs['auto'];
  String title = '',
      date = DateTime.now().toString().substring(0, 10),
      fee = '0',
      percent = '0',
      list = '';
  int lives = 1;
  final allocations = <String, int>{};
  final editor = TextEditingController();
  @override
  void dispose() {
    editor.dispose();
    super.dispose();
  }

  void sync(String value, {bool external = false}) {
    final before = entrants;
    setState(() {
      list = value;
      final next = entrants;
      for (final (i, t) in next.indexed) {
        if (before.length == next.length &&
            !next.contains(before[i]) &&
            allocations.containsKey(before[i])) {
          allocations[t] = allocations[before[i]]!;
        }
      }
      allocations.removeWhere((key, _) => !next.contains(key));
      if (external) {
        editor.value = TextEditingValue(
          text: list,
          selection: TextSelection.collapsed(offset: list.length),
        );
      }
    });
  }

  void toggle(String name) {
    final selected = entrants.toSet();
    if (!selected.remove(name)) selected.add(name);
    sync(selected.join('\n'), external: true);
  }

  bool saving = false;
  final names = ['', ''], rosters = ['', ''];
  final counts = {for (final name in normal) name: 1};
  List<String> get entrants => cup
      ? list
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList()
      : names.map((s) => s.trim()).toList();
  Future<void> save() async {
    if (saving) return;
    FocusScope.of(context).unfocus();
    final d = ref.read(arena), id = uid(), n = entrants;
    if (n.length < 2 ||
        n.any((a) => a.isEmpty) ||
        n.toSet().length != n.length) {
      toast('حداقل دو نام متفاوت برای تیم‌ها وارد کنید');
      return;
    }
    if (number(target) < 2 ||
        number(target) > 999 ||
        number(players) < 1 ||
        number(players) > 99) {
      toast('هدف بین ۲ تا ۹۹۹ و بازیکنان بین ۱ تا ۹۹ نفر');
      return;
    }
    if (cup &&
        (title.trim().isEmpty ||
            date.isEmpty ||
            number(fee) < 0 ||
            number(fee) > 1000000000000 ||
            number(percent) < 0 ||
            number(percent) > 100)) {
      toast('نام، تاریخ، ورودی و درصد را بررسی کنید');
      return;
    }
    final Json config = {
      'names': n,
      'shah': shah,
      'auto': auto,
      'target': number(target),
      'players': number(players),
      'cards': shah
          ? {}
          : {
              for (final e in counts.entries)
                if (e.value > 0) e.key: e.value,
            },
      'descriptions': d.prefs['custom'],
      'rosters': {
        for (int i = 0; i < n.length; i++)
          n[i]: cup ? d.teams[n[i]] ?? [] : splitNames(rosters[i]),
      },
      if (cup) ...{
        'title': title.trim(),
        'date': date,
        'counts': [for (final t in n) allocations[t] ?? lives],
        'lives': n.map((t) => allocations[t] ?? lives).reduce(max),
        'fee': number(fee),
        'percent': number(percent),
        'seed': Random.secure().nextInt(1 << 31),
      },
    };
    if (cup && n.length > 1024) {
      toast('حداکثر ۱۰۲۴ تیم مجاز است');
      return;
    }
    saving = true;
    if (cup && (!await approveDraw(context, config) || !mounted)) {
      saving = false;
      return;
    }
    final ok = await d.send(id, cup ? 'cup' : 'new', {'config': config});
    saving = false;
    if (ok && mounted) context.pushReplacement('/${cup ? 'cup' : 'match'}/$id');
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(arena);
    final selected = entrants.toSet().toList();
    final cards = [
      ...normal,
      ...(d.prefs['custom'] as Map).keys.cast<String>(),
    ];
    counts.removeWhere((k, _) => !cards.contains(k));
    final rules = <Widget>[
      heading('قوانین مسابقه'),
      Row(
        children: [
          Expanded(
            child: field(
              'امتیاز هدف',
              target,
              (s) => target = s,
              numeric: true,
              key: ValueKey(shah),
            ),
          ),
          gap,
          Expanded(
            child: field(
              'نفرات هر تیم',
              players,
              (s) => players = s,
              numeric: true,
            ),
          ),
        ],
      ),
      SwitchListTile(
        title: const Text('شروع خودکار زمان‌سنج'),
        value: auto,
        onChanged: (v) => setState(() => auto = v),
      ),
      heading(shah ? 'بازار کارت‌ها • هزینه به ژتون' : 'کارت‌ها برای هر تیم'),
      if (shah) ...[
        for (final e in prices.entries)
          tile(e.key, Icons.style_outlined, null, end: Text(fa(e.value))),
        tile(counter, Icons.reply, null, note: 'هزینه کارت حریف به‌علاوه یک'),
      ] else ...[
        Wrap(
          children: [
            TextButton(
              onPressed: () => setState(() => counts.clear()),
              child: const Text('حذف همه'),
            ),
            TextButton.icon(
              onPressed: () => custom(context, d),
              icon: const Icon(Icons.add),
              label: const Text('کارت سفارشی'),
            ),
          ],
        ),
        for (final name in cards)
          tile(
            name,
            Icons.style,
            null,
            note: d.prefs['custom'][name],
            end: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: (counts[name] ?? 0) == 0
                      ? null
                      : () => setState(() => counts[name] = counts[name]! - 1),
                  icon: const Icon(Icons.remove),
                ),
                Text(fa(counts[name] ?? 0)),
                IconButton(
                  onPressed: counts[name] == 99
                      ? null
                      : () => setState(
                          () => counts[name] = (counts[name] ?? 0) + 1,
                        ),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
      ],
    ];
    if (!cup) {
      return page(
        'داوری ${mode(shah)}',
        [
          for (int i = 0; i < 2; i++) ...[
            Row(
              children: [
                Expanded(
                  child: heading(
                    i == 0 ? 'تیم اول • صاحب گل' : 'تیم دوم • حدس‌زن',
                  ),
                ),
                if (d.teams.isNotEmpty)
                  PopupMenuButton<String>(
                    tooltip: 'انتخاب تیم',
                    icon: const Icon(Icons.group_add_outlined, color: green),
                    itemBuilder: (_) => [
                      for (final t in d.teams.keys)
                        PopupMenuItem(value: t, child: Text(t)),
                    ],
                    onSelected: (v) => setState(() {
                      names[i] = v;
                      rosters[i] = d.teams[v]!.join('، ');
                      listKey++;
                    }),
                  ),
              ],
            ),
            field(
              'نام تیم',
              names[i],
              (v) => names[i] = v,
              key: ValueKey('n$i$listKey'),
            ),
            field(
              'بازیکنان با ویرگول • اختیاری',
              rosters[i],
              (v) => rosters[i] = v,
              key: ValueKey('r$i$listKey'),
            ),
          ],
          ...rules,
        ],
        bottom: action(
          'شروع مسابقه',
          Icons.play_arrow_rounded,
          save,
          bg: shah ? gold : green,
        ),
      );
    }
    final values = [for (final t in selected) allocations[t] ?? lives];
    final total = values.fold<int>(0, (a, b) => a + b);
    final branches = values.fold<int>(0, max);
    final income = selected.length * number(fee).clamp(0, 1000000000000);
    final cut = income * number(percent).clamp(0, 100) ~/ 100;
    Widget section(IconData icon, String title) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: green, size: 21),
          gap,
          Text(title, style: style(17)),
        ],
      ),
    );
    Widget price(String name, int value, {bool prize = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(name, style: style(13, prize ? cream : dim))),
          Flexible(
            child: Text(
              '${amount(value)} تومان',
              style: style(prize ? 16 : 14, prize ? green : cream),
            ),
          ),
        ],
      ),
    );
    Widget stat(String name, int value) => Expanded(
      child: Column(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            child: Text(
              fa(value),
              key: ValueKey(value),
              style: style(21, green),
            ),
          ),
          Text(name, style: style(12, dim), textAlign: TextAlign.center),
        ],
      ),
    );
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(title: const Text('تورنومنت جدید')),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          section(
                            Icons.emoji_events_outlined,
                            'مشخصات تورنومنت',
                          ),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: field(
                                  'نام تورنومنت',
                                  title,
                                  (v) => title = v,
                                ),
                              ),
                              gap,
                              Expanded(
                                flex: 2,
                                child: field('تاریخ', date, (v) => date = v),
                              ),
                            ],
                          ),
                          SegmentedButton<bool>(
                            segments: [
                              for (final b in [false, true])
                                ButtonSegment(value: b, label: Text(mode(b))),
                            ],
                            selected: {shah},
                            onSelectionChanged: (v) => setState(() {
                              shah = v.first;
                              target = shah ? '21' : '${prefs['target']}';
                            }),
                          ),
                          gap,
                          rules[1],
                          ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                            title: Text(
                              'قوانین و کارت‌ها',
                              style: style(14, dim),
                            ),
                            children: rules.skip(2).toList(),
                          ),
                          section(Icons.groups_outlined, 'تیم‌ها و حساب‌ها'),
                          Row(
                            children: [
                              Expanded(
                                child: Text('حساب پیش‌فرض', style: style(14)),
                              ),
                              SegmentedButton<int>(
                                showSelectedIcon: false,
                                style: SegmentedButton.styleFrom(
                                  selectedBackgroundColor: green,
                                  selectedForegroundColor: ink,
                                  visualDensity: VisualDensity.compact,
                                ),
                                segments: [
                                  for (final v in accountChoices)
                                    ButtonSegment(
                                      value: v,
                                      label: Text(
                                        fa(v),
                                        key: ValueKey('default-$v'),
                                      ),
                                    ),
                                ],
                                selected: {lives},
                                onSelectionChanged: (s) =>
                                    setState(() => lives = s.first),
                              ),
                            ],
                          ),
                          gap,
                          TextFormField(
                            key: const ValueKey('team-names'),
                            controller: editor,
                            minLines: 1,
                            maxLines: 3,
                            keyboardType: TextInputType.multiline,
                            onChanged: sync,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.group_add_outlined),
                              labelText: 'افزودن تیم • هر نام در یک خط',
                            ),
                          ),
                          if (d.teams.isNotEmpty) ...[
                            gap,
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 132),
                              child: SingleChildScrollView(
                                primary: false,
                                child: Wrap(
                                  spacing: 6,
                                  children: [
                                    for (final t in d.teams.keys)
                                      FilterChip(
                                        key: ValueKey('saved-$t'),
                                        label: Text(t),
                                        showCheckmark: true,
                                        checkmarkColor: ink,
                                        selectedColor: green,
                                        labelStyle: style(
                                          13,
                                          selected.contains(t) ? ink : cream,
                                        ),
                                        selected: selected.contains(t),
                                        onSelected: (_) {
                                          FocusScope.of(context).unfocus();
                                          toggle(t);
                                        },
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],

                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  fa('${selected.length} تیم انتخاب شده'),
                                  style: style(13, dim),
                                ),
                              ),
                              TextButton(
                                onPressed: selected.isEmpty
                                    ? null
                                    : () async {
                                        if (allocations.values.any(
                                              (v) => v != lives,
                                            ) &&
                                            !await confirm(
                                              context,
                                              'اعمال به همه تیم‌ها',
                                              fa(
                                                'تعداد حساب همه تیم‌ها به $lives تغییر می‌کند و تنظیم‌های دستی پاک می‌شوند.',
                                              ),
                                            )) {
                                          return;
                                        }
                                        if (mounted) {
                                          setState(allocations.clear);
                                        }
                                      },
                                child: const Text('اعمال به همه تیم‌ها'),
                              ),
                            ],
                          ),
                          AccountList(
                            selected,
                            values,
                            (i, v) =>
                                setState(() => allocations[selected[i]] = v),
                            remove: (i) => toggle(selected[i]),
                          ),
                          TextButton.icon(
                            onPressed: () => context.push('/manage/teams'),
                            icon: const Icon(Icons.person_add_alt, size: 18),
                            label: const Text('مدیریت تیم‌ها و بازیکنان'),
                          ),
                          section(Icons.payments_outlined, 'امور مالی'),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: field(
                                  'ورودی هر تیم • تومان',
                                  fee,
                                  (s) => setState(
                                    () => fee = s.replaceAll('٬', ''),
                                  ),
                                  numeric: true,
                                  key: const ValueKey('fee'),
                                ),
                              ),
                              gap,
                              Expanded(
                                flex: 2,
                                child: field(
                                  'درصد برگزارکننده',
                                  percent,
                                  (s) => setState(() => percent = s),
                                  numeric: true,
                                  key: const ValueKey('percent'),
                                ),
                              ),
                            ],
                          ),
                          price('کل ورودی', income),
                          price('سهم برگزارکننده', cut),
                          gap,
                          box(
                            Column(
                              children: [
                                Row(
                                  children: [
                                    stat('تعداد تیم‌ها', selected.length),
                                    stat('تعداد کل اکانت‌ها', total),
                                    stat('تعداد برکت‌ها', branches),
                                  ],
                                ),
                                const Divider(height: 24),
                                price(
                                  'مبلغ جایزه قهرمان',
                                  income - cut,
                                  prize: true,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (MediaQuery.sizeOf(context).height - keyboard > 220)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: action(
                        'قرعه‌کشی و ساخت جدول',
                        Icons.shuffle,
                        save,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  int listKey = 0;
}
