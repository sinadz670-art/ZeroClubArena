import 'social.dart';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import '../core/ui.dart';

List<String> splitNames(String value) => value
    .split(RegExp('[،,\n]'))
    .map((s) => s.trim())
    .where((s) => s.isNotEmpty)
    .toList();
Future<void> custom(
  BuildContext context,
  Desk d, {
  String? old,
  bool team = false,
}) async {
  String name = old ?? '',
      detail = old == null
          ? ''
          : team
          ? d.teams[old]!.join('، ')
          : d.prefs['custom'][old];
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(team ? 'تیم و بازیکنان' : 'کارت سفارشی'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (team && old != null)
              heading(old)
            else
              field('نام', name, (v) => name = v),
            field(
              team ? 'بازیکنان با ویرگول' : 'توضیحات',
              detail,
              (v) => detail = v,
              lines: 2,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('ذخیره'),
        ),
      ],
    ),
  );
  if (ok != true) return;
  name = name.trim();
  if (name.isEmpty ||
      (!team && normal.contains(name)) ||
      name != old &&
          (team
              ? d.teams.containsKey(name)
              : d.prefs['custom'].containsKey(name))) {
    toast('نام خالی یا تکراری است');
    return;
  }
  if (team) {
    await d.send('team-$name', 'team', {
      'name': name,
      'roster': splitNames(detail),
    });
  } else {
    final p = copy(d.prefs);
    p['custom'].remove(old);
    p['custom'][name] = detail;
    await d.send('settings', 'prefs', {'value': p});
  }
}

class Manage extends ConsumerStatefulWidget {
  final String kind;
  const Manage(this.kind, {super.key});
  @override
  ConsumerState<Manage> createState() => _Manage();
}

class _Manage extends ConsumerState<Manage> {
  late Json p = copy(ref.read(arena).prefs);
  bool waiting = false;
  Future<void> backup(Desk d, bool restore) async {
    setState(() => waiting = true);
    try {
      if (!restore) {
        final result = await FilePicker.platform.saveFile(
          fileName: 'zero-${uid()}.json',
          bytes: utf8.encode(await d.store.backup()),
        );
        if (result != null) toast('نسخه پشتیبان ذخیره شد');
      } else {
        final file = await FilePicker.platform.pickFiles(withData: true);
        if (file == null) return;
        final raw = utf8.decode(file.files.single.bytes!);
        final info = d.store.inspect(raw);
        if (!mounted ||
            !await confirm(
              context,
              'جایگزینی همه اطلاعات؟',
              'نسخه ${info['schema']} • ${info['created']}\n${fa(info['commands'].length)} رویداد\nاطلاعات فعلی جایگزین می‌شود.',
            )) {
          return;
        }
        await d.store.restore(raw);
        await d.load();
        toast('بازیابی انجام شد');
      }
    } catch (_) {
      toast('خطا در فایل یا نسخه پشتیبان. عملیات انجام نشد.');
    } finally {
      if (mounted) setState(() => waiting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(arena);
    if (widget.kind == 'backup') {
      return page('پشتیبان‌گیری و بازیابی', [
        heading('نسخه محلی • ساختار ${fa(d.store.schemaVersion)}'),
        const Text(
          'حذف برنامه می‌تواند داده‌های داخلی را پاک کند. برای بازیابی پس از نصب مجدد، فایل پشتیبان را خارج از برنامه در محل امن نگه دارید. فایل شامل اسامی و سوابق است.',
        ),
        gap,
        if (waiting)
          const LinearProgressIndicator()
        else ...[
          action('ذخیره نسخه پشتیبان', Icons.save_alt, () => backup(d, false)),
          gap,
          action(
            'بازیابی از فایل',
            Icons.restore,
            () => backup(d, true),
            bg: cream,
          ),
        ],
      ]);
    }
    final team = widget.kind == 'teams';
    return page(
      team ? 'مدیریت تیم‌ها' : 'تنظیمات',
      [
        if (!team) ...[
          heading('پیش‌فرض مسابقات جدید'),
          field(
            'امتیاز هدف گل یا پوچ',
            '${p['target']}',
            (v) => p['target'] = number(v),
            numeric: true,
          ),
          field(
            'نفرات هر تیم',
            '${p['players']}',
            (v) => p['players'] = number(v),
            numeric: true,
          ),
          SwitchListTile(
            title: const Text('شروع خودکار زمان‌سنج'),
            value: p['auto'],
            onChanged: (v) => setState(() => p['auto'] = v),
          ),
          action('ذخیره تنظیمات', Icons.check, () async {
            if (p['players'] < 1 ||
                p['players'] > 99 ||
                p['target'] < 2 ||
                p['target'] > 999) {
              toast('تعداد یا امتیاز نامعتبر است');
              return;
            }
            p['custom'] = d.prefs['custom'];
            if (await d.send('settings', 'prefs', {'value': p})) {
              toast('ذخیره شد');
            }
          }),
          heading('کارت‌های سفارشی'),
        ],
        for (final String name in team ? d.teams.keys : d.prefs['custom'].keys)
          tile(
            name,
            team ? Icons.groups : Icons.style,
            () => custom(context, d, old: name, team: team),
            note: team ? d.teams[name]!.join('، ') : d.prefs['custom'][name],
            end: IconButton(
              icon: const Icon(Icons.delete_outline, color: red),
              onPressed: () async {
                if (await confirm(context, 'حذف $name از فهرست آینده؟')) {
                  if (team) {
                    await d.send('team-$name', 'hide', {'name': name});
                  } else {
                    final v = copy(d.prefs);
                    v['custom'].remove(name);
                    await d.send('settings', 'prefs', {'value': v});
                  }
                }
              },
            ),
          ),
        if (!team) const Social(),
        if (!team)
          TextButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'ZERO CLUB Arena',
              applicationVersion: '1.0.4',
            ),
            child: const Text('نسخه و مجوزها'),
          ),
      ],
      bottom: action(
        team ? 'افزودن تیم' : 'افزودن کارت',
        Icons.add,
        () => custom(context, d, team: team),
      ),
    );
  }
}
