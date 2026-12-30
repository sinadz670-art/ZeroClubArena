import 'dart:convert';
import 'dart:math';
import '../core/ui.dart';

Future<bool> approveDraw(BuildContext context, Json options) async {
  final plan = planDraw(List<int>.from(options['counts']), options['seed']);
  if (!plan.warning) return true;
  if (!await confirm(
    context,
    'تأیید شرایط قرعه',
    fa(plan.explain(options['names'])),
  )) {
    return false;
  }
  options['approved'] = true;
  return true;
}

class AccountList extends StatefulWidget {
  final List<String> names;
  final List<int> counts;
  final void Function(int, int) change;
  final void Function(int)? remove;
  const AccountList(
    this.names,
    this.counts,
    this.change, {
    super.key,
    this.remove,
  });
  @override
  State<AccountList> createState() => _AccountList();
}

class _AccountList extends State<AccountList> {
  final controller = ScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(AccountList old) {
    super.didUpdateWidget(old);
    if (widget.names.length <= old.names.length) return;
    final index = widget.names.lastIndexWhere((n) => !old.names.contains(n));
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) return;
      Scrollable.ensureVisible(
        context,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
      final pos = controller.position;
      final target = ((index + 1) * 58.0 - pos.viewportDimension).clamp(
        0.0,
        pos.maxScrollExtent,
      );
      if (index * 58 < pos.pixels || target > pos.pixels) {
        controller.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.names.isNotEmpty)
          box(
            SizedBox(
              height: min(4, widget.names.length) * 58.0,
              child: Scrollbar(
                controller: controller,
                child: ListView.builder(
                  key: const ValueKey('accounts-list'),
                  controller: controller,
                  primary: false,
                  itemExtent: 58,
                  itemCount: widget.names.length,
                  itemBuilder: (_, i) => Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.names[i],
                          key: ValueKey('selected-$i'),
                          style: style(14),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final v in accountChoices)
                        Semantics(
                          button: true,
                          selected: widget.counts[i] == v,
                          label: '${widget.names[i]} • ${fa(v)} حساب',
                          child: InkWell(
                            key: ValueKey('account-$i-$v'),
                            onTap: () => widget.change(i, v),
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 2),
                              width: 30,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: widget.counts[i] == v ? green : ink,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text(
                                fa(v),
                                style: style(
                                  14,
                                  widget.counts[i] == v ? ink : cream,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (widget.remove != null)
                        IconButton(
                          tooltip: 'حذف ${widget.names[i]}',
                          onPressed: () => widget.remove!(i),
                          icon: const Icon(Icons.close, size: 17),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            pad: 6,
          ),
      ],
    );
  }
}

Future<void> redraw(
  BuildContext context,
  Desk desk,
  String id,
  Cup c, {
  bool convert = false,
}) async {
  final counts = c.counts;
  final names = List<String>.from(c.data['names']);
  final edit = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        title: Text(convert ? 'ساخت نسخه حذفی' : 'تغییر حساب‌ها'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (counts.contains(3))
                  const Text(
                    'برای تیم‌های بدون انتخاب، ۳ حساب را به ۱، ۲ یا ۴ تغییر دهید.',
                  ),
                AccountList(names, counts, (i, v) => set(() => counts[i] = v)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: counts.contains(3)
                ? null
                : () => Navigator.pop(ctx, true),
            child: const Text('قرعه‌کشی مجدد'),
          ),
        ],
      ),
    ),
  );
  if (edit != true || !context.mounted) return;
  final retain =
      convert && c.fixed && jsonEncode(counts) == jsonEncode(c.counts);
  final Json options = {
    'names': names,
    'counts': counts,
    'seed': retain ? c.data['seed'] : Random.secure().nextInt(1 << 31),
  };
  if (!await approveDraw(context, options) || !context.mounted) return;
  if (!await confirm(
    context,
    'بازسازی جدول «${c.data['title']}»؟',
    convert
        ? (retain
              ? 'نسخه حذفی با همان نتایج مقدماتی ساخته می‌شود. نتایج قهرمانی فقط در نسخه اصلی حفظ می‌شوند.'
              : 'با تغییر قرعه، نسخه حذفی از ابتدا شروع می‌شود. همه نتایج در نسخه اصلی حفظ می‌شوند.')
        : 'قرعه و مسیرهای قبلی جایگزین می‌شوند. پس از ثبت نخستین نتیجه تغییر حساب ممکن نیست.',
  )) {
    return;
  }
  if (convert) {
    final Json config = jsonDecode(
      (await desk.store.one(
        'SELECT config FROM cups WHERE id=?',
        id,
      ))['config'],
    );
    final target = uid();
    config.remove('approved');
    config.addAll({
      ...options,
      'title': "${c.data['title']} • حذفی",
      'lives': counts.reduce(max),
      'rosters': {for (final name in names) name: desk.teams[name] ?? []},
    });
    final ok = await desk.send(target, 'cup', {
      'config': config,
      'converted': true,
      'confirm': true,
      if (retain)
        'qualifiers': [
          for (final g in c.games)
            if (g['b'] >= 0 && g['win'] != null && c.ready(g)) g,
        ],
    });
    if (ok && context.mounted) context.push('/cup/$target');
    return;
  }
  await desk.send(id, 'redraw', {
    ...options,
    'revision': c.data['revision'] ?? 0,
    'confirm': true,
  });
}
