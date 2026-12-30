import 'dart:convert';
import 'dart:math';
import 'duel.dart';
export 'duel.dart';

const resetCard = 'خالی بازی مجدد', counter = 'رودست';
const tokenLimit = 10;
const lasting = {'شاه کش', 'صندوقی'};
const normal = [
  'سنگ مفت گنجشک مفت',
  'یک تیر و دو نشان',
  resetCard,
  'گوی بزرگ',
  'آنتن',
  'حذف یک دست',
  'گوی صدا دار',
  'دوئل',
];
const prices = {
  'چشم تو چشم': 5,
  'شاه کش': 7,
  'ناز شصت': 4,
  'خالی بازی': 1,
  'صندوقی': 3,
  'بختک': 5,
  'تفتیش': 3,
};
Json copy(Json s) => jsonDecode(jsonEncode(s));
Json start(List names, Json config, {bool duel = false, int now = 0}) {
  final int target = config['target'], players = config['players'];
  check(target >= 2 && target <= 999 && players >= 1 && players <= 99);
  check(
    names.length >= 2 &&
        names.length <= (duel ? 4 : 2) &&
        names.toSet().length == names.length &&
        names.every((n) => n is String && n.trim().isNotEmpty),
  );
  final cards = Map<String, int>.from(config['cards']);
  check(cards.values.every((v) => v > 0 && v <= 99));
  return copy({
    ...config,
    'names': names,
    'scores': [0, 0],
    'tokens': [0, 0],
    'stock': [cards, cards],
    'used': [0, 0],
    'holder': 0,
    'hand': 1,
    'cube': 1,
    'offer': 0,
    'pending': null,
    'duel': duel,
    'attempts': [],
    'winner': null,
    'abandoned': false,
    'elapsed': 0,
    'since': config['auto'] == true ? now : null,
  });
}

extension Rules on Json {
  int balance(int side) => min<int>(tokenLimit, this['tokens'][side]);
  List get effects => this['effects'] ?? const [];
  int get point => this['target'] - 1;
  bool get shah => this['shah'];
  int get holder => this['holder'];
  int get high => max<int>(this['scores'][0], this['scores'][1]);
  bool get holderAtPoint => this['scores'][holder] == point;
  bool get finalHand => shah && high == point;
  bool get closed => this['winner'] != null || this['abandoned'];
  int get quota => this['players'] * (high == point ? 2 : 1);
  int get offer => this['offer'];
  int get responder => offer == 4 ? 1 - holder : holder;
  int get proposer => offer == 2 ? holder : 1 - holder;
  int get nextCube => const {0: 2, 2: 4, 4: 6, 6: 0}[offer]!;
  bool get free => offer == 0 && this['pending'] == null;
  bool canReplay(int team) =>
      !closed &&
      !this['duel'] &&
      free &&
      team == holder &&
      this['used'][team] < quota;
  bool canRaise(int team, int value) =>
      shah &&
      !closed &&
      !this['duel'] &&
      this['pending'] == null &&
      this['cube'] == 1 &&
      team == proposer &&
      value > 0 &&
      value == nextCube &&
      high + value <= point;
  int? price(int team, String name) {
    final p = this['pending'];
    if (!shah || offer != 0 || closed || this['duel']) return null;
    if (p == null) return prices[name];
    return name == counter && p['team'] != team ? p['cost'] + 1 : null;
  }

  int elapsedAt(int now) =>
      this['elapsed'] +
      (this['since'] == null ? 0 : max<int>(0, now - (this['since'] as int)));
}

void endHand(Json s) {
  s['hand']++;
  s['cube'] = 1;
  s['offer'] = 0;
  s['used'] = [0, 0];
}

Json move(
  Json before,
  String op,
  int team, {
  String card = '',
  int value = 0,
  required int now,
}) => _move(before, op, team, card: card, value: value, now: now, rules: 3);

// Old journals must reproduce the scores, timers and token balances they recorded.
Json historicalMove(Json before, Json command) => _move(
  before,
  command['op'],
  command['side'],
  card: command['card'] ?? '',
  value: command['value'] ?? 0,
  now: command['time'],
  rules: command['handRules'] == 2 ? 2 : 1,
);

Json _move(
  Json before,
  String op,
  int team, {
  required String card,
  required int value,
  required int now,
  required int rules,
}) {
  final s = copy(before);
  check(!s.closed && team >= 0 && team < s['names'].length);
  final legacy = rules == 1;
  if (rules == 3 && s.shah) {
    for (int i = 0; i < 2; i++) {
      s['tokens'][i] = s.balance(i);
    }
  }
  void pause() {
    s['elapsed'] = s.elapsedAt(now);
    s['since'] = null;
  }

  if (op == 'start') {
    check(s['since'] == null);
    s['since'] = now;
    return s;
  }
  if (op == 'pause') {
    check(s['since'] != null);
    pause();
    return s;
  }
  if (op == 'reset') {
    pause();
    s['elapsed'] = 0;
    return s;
  }
  if (op == 'abandon') {
    pause();
    s['abandoned'] = true;
    s.remove('effects');
    return s;
  }
  if (op == 'dispel') {
    check(s.shah && rules == 3);
    final index = s.effects.indexWhere((e) => e['id'] == value);
    check(index >= 0);
    final effect = s.effects[index];
    final cost = prices[effect['card']]! + 1;
    check(team == 1 - effect['team'] && s.balance(team) >= cost);
    s['tokens'][team] -= cost;
    s.effects.removeAt(index);
    return s;
  }
  if (s['duel']) {
    check(op == 'hit' || op == 'miss');
    final d = Duel.read(s)..play(team, op == 'hit');
    s['attempts'].add(op == 'hit');
    s['winner'] = d.winner;
  } else {
    final List scores = s['scores'], tokens = s['tokens'];
    switch (op) {
      case 'raise':
        check(s.canRaise(team, value));
        s['offer'] = value;
        tokens[team] = rules == 3
            ? min<int>(tokenLimit, tokens[team] + 2)
            : tokens[team] + 2;
      case 'accept':
      case 'reject':
        check(s.offer != 0 && team == s.responder);
        if (op == 'accept') {
          s['cube'] = s.offer;
          s['offer'] = 0;
        } else {
          s['holder'] = 1 - s.holder;
          endHand(s);
        }
      case 'use':
        if (s.shah) {
          final cost = s.price(team, card);
          check(cost != null && tokens[team] >= cost);
          tokens[team] -= cost!;
          s['pending'] = card == counter
              ? null
              : {'team': team, 'card': card, 'cost': cost};
        } else {
          final stock = s['stock'][team];
          check((stock[card] ?? 0) > 0);
          stock[card]--;
          if (card == resetCard) s['used'][team] = 0;
        }
      case 'resolve':
        check(s['pending']?['team'] == team);
        if (rules == 3 && lasting.contains(s['pending']['card'])) {
          final id = (s['effectSeq'] ?? 0) + 1;
          s['effectSeq'] = id;
          (s['effects'] ??= []).add({...s['pending'] as Json, 'id': id});
        }
        s['pending'] = null;
      case 'replay':
        check(legacy ? s.free && s['used'][team] < s.quota : s.canReplay(team));
        s['used'][team]++;
      case 'role':
        check(s.free && s['cube'] == 1 && team != s.holder);
        s['holder'] = team;
      case 'correct':
        check(
          s.free &&
              s['cube'] == 1 &&
              value >= 0 &&
              value <= (s.shah ? s.point : s['target']) &&
              value != scores[team],
        );
        scores[team] = value;
        if (value == s['target']) s['winner'] = team;
      case 'hand':
      case 'blank':
        check(s.free);
        if (s.finalHand) {
          check(
            op == 'hand' && scores[s.holder] == s.point,
            'ابتدا صاحب گل را مشخص کنید',
          );
          if (team == s.holder) {
            scores[team]++;
            s['winner'] = team;
          } else {
            s['duel'] = true;
          }
        } else if (!legacy &&
            op == 'hand' &&
            !s.shah &&
            s.holderAtPoint &&
            team != s.holder) {
          scores[s.holder] = max<int>(0, s.point - 3);
          s['holder'] = team;
        } else if (op == 'hand') {
          scores[team] += s['cube'];
          s['holder'] = team;
          if (scores[team] == s['target']) s['winner'] = team;
        } else {
          check(!s.shah);
          s['holder'] = team;
        }
        endHand(s);
      default:
        throw StateError('عملیات ناشناخته');
    }
  }
  if (rules == 3 && s['hand'] != before['hand']) {
    s['elapsed'] = 0;
    s['since'] = null;
  }
  if (s.closed) {
    pause();
    s.remove('effects');
  }
  return s;
}
