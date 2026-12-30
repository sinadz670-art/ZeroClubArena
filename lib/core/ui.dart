import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter/services.dart';
import 'database/store.dart';
import '../engines/game.dart';
export '../engines/game.dart';
export '../engines/tournament.dart';
export 'package:material_ui/material_ui.dart';
export 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:go_router/go_router.dart';

const green = Color(0xffb1d960),
    gold = Color(0xffffca61),
    cream = Color(0xfff1e9d1),
    panel = Color(0xff171a17),
    dim = Color(0xffaeb4a7),
    ink = Color(0xff0a0a0a),
    edge = Color(0xff30352e),
    red = Color(0xffff7771);
const gap = SizedBox(height: 12, width: 12);
String fa(Object? v) => '$v'.replaceAllMapped(
  RegExp('[0-9]'),
  (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
);
int number(String text) =>
    int.tryParse(
      text
          .replaceAllMapped(
            RegExp('[۰-۹]'),
            (m) => '۰۱۲۳۴۵۶۷۸۹'.indexOf(m[0]!).toString(),
          )
          .replaceAll(',', ''),
    ) ??
    -1;
String amount(Object? v) =>
    fa('$v'.replaceAllMapped(RegExp(r'\d(?=(\d{3})+$)'), (m) => '${m[0]}٬'));
String dateOf(int time) =>
    DateTime.fromMillisecondsSinceEpoch(time).toString().substring(0, 16);
int get now => DateTime.now().millisecondsSinceEpoch;
String uid() => DateTime.now().microsecondsSinceEpoch.toString();
String mode(bool shah) => shah ? 'شاه‌گل' : 'گل یا پوچ';
final messenger = GlobalKey<ScaffoldMessengerState>();
void toast(String msg) {
  messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

Future<bool> confirm(
  BuildContext context,
  String title, [
  String? detail,
]) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: detail == null
            ? null
            : SingleChildScrollView(child: Text(detail)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تأیید'),
          ),
        ],
      ),
    ) ??
    false;
TextStyle style(
  double size, [
  Color color = cream,
  FontWeight weight = FontWeight.w800,
]) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: weight,
  fontVariations: [FontVariation('wght', weight.value.toDouble())],
);
Widget heading(String title) => Padding(
  padding: const EdgeInsets.only(top: 18, bottom: 10),
  child: Text(title, style: style(18)),
);
Widget box(
  Widget child, {
  Color color = panel,
  Color line = edge,
  double pad = 14,
}) => Container(
  padding: EdgeInsets.all(pad),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: line),
  ),
  child: child,
);
Widget action(
  String title,
  IconData icon,
  VoidCallback? tap, {
  Color bg = green,
}) => FilledButton.icon(
  style: FilledButton.styleFrom(
    backgroundColor: bg,
    foregroundColor: ink,
    minimumSize: const Size(48, 52),
    padding: const EdgeInsets.symmetric(horizontal: 12),
  ),
  onPressed: tap,
  icon: Icon(icon),
  label: Text(
    title,
    textAlign: TextAlign.center,
    style: style(16, tap == null ? dim : ink),
  ),
);
Widget tile(
  String title,
  IconData icon,
  VoidCallback? tap, {
  String? note,
  Color color = green,
  Widget? end,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 9),
  child: Material(
    color: panel,
    borderRadius: BorderRadius.circular(18),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Icon(icon, color: color),
      title: Text(title, style: style(15)),
      subtitle: note == null
          ? null
          : Text(note, style: style(13, dim, FontWeight.w500)),
      onTap: tap,
      trailing:
          end ??
          (tap == null
              ? null
              : const Icon(Icons.arrow_forward_ios_rounded, size: 15)),
    ),
  ),
);
Widget page(
  String title,
  List<Widget> children, {
  List<Widget>? actions,
  Widget? bottom,
}) => Scaffold(
  appBar: AppBar(title: Text(title), actions: actions),
  bottomNavigationBar: bottom == null
      ? null
      : SafeArea(
          child: Padding(padding: const EdgeInsets.all(12), child: bottom),
        ),
  body: SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 34),
          children: children,
        ),
      ),
    ),
  ),
);
Widget field(
  String title,
  String initial,
  ValueChanged<String> set, {
  bool numeric = false,
  int lines = 1,
  Key? key,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextFormField(
    key: key,
    initialValue: initial,
    onChanged: set,
    keyboardType: numeric ? TextInputType.number : TextInputType.multiline,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 10,
    decoration: InputDecoration(labelText: title),
  ),
);
final arena = ChangeNotifierProvider<Desk>((ref) => throw UnimplementedError());

class Desk extends ChangeNotifier {
  final Store store;
  Desk(this.store);
  Map<String, Json> matches = {}, cups = {};
  Map<String, List<String>> teams = {};
  Json prefs = {'players': 3, 'target': 11, 'auto': false, 'custom': {}};
  bool busy = false;
  String last = '';
  final watch = Stopwatch()..start();
  int stamped = -1000;
  Future<void> load() async {
    final settings = await store.rows('SELECT * FROM settings');
    prefs = settings.isEmpty
        ? {'players': 3, 'target': 11, 'auto': false, 'custom': {}}
        : jsonDecode(settings.single['value']);
    teams = {
      for (final r in await store.rows(
        'SELECT name FROM teams WHERE active=1 ORDER BY name',
      ))
        r['name']: <String>[],
    };
    for (final p in await store.rows(
      'SELECT * FROM players ORDER BY ordinal',
    )) {
      teams[p['team']]?.add(p['name']);
    }
    cups = {
      for (final r in await store.rows(
        'SELECT id,state FROM cups ORDER BY rowid DESC',
      ))
        r['id']: jsonDecode(r['state']),
    };
    matches = {
      for (final r in await store.rows(
        'SELECT matches.*,events.at_ms FROM matches JOIN events ON revision=events.id ORDER BY revision DESC',
      ))
        r['id']: {...r, 's': jsonDecode(r['state'])},
    };
    notifyListeners();
  }

  Future<bool> send(String id, String op, [Json args = const {}]) async {
    final signature = '$id/$op/${args['game']}/${args['side']}';
    if (busy ||
        last == signature && watch.elapsedMilliseconds - stamped < 350) {
      return false;
    }
    busy = true;
    try {
      await store.apply({...args, 'id': id, 'op': op, 'time': now});
      last = signature;
      stamped = watch.elapsedMilliseconds;
      if (matches.containsKey(id)) {
        final previous = matches[id]!;
        final row = await store.one(
          'SELECT m.*,e.at_ms FROM matches m JOIN events e ON m.revision=e.id WHERE m.id=?',
          id,
        );
        final Json state = jsonDecode(row['state']);
        if (row['cup'] != null &&
            (state.closed || (previous['s'] as Json).closed)) {
          cups[row['cup']] = jsonDecode(
            (await store.one(
              'SELECT state FROM cups WHERE id=?',
              row['cup'],
            ))['state'],
          );
        }
        matches.remove(id);
        matches = {
          id: {...row, 's': state},
          ...matches,
        };
        notifyListeners();
      } else {
        await load();
      }
      HapticFeedback.mediumImpact();
      return true;
    } catch (e) {
      toast(
        e is StateError
            ? e.message
            : 'ثبت نشد. اطلاعات ورودی و وابستگی بازی‌ها را بررسی کنید.',
      );
      return false;
    } finally {
      busy = false;
    }
  }
}
