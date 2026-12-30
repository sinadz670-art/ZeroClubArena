import 'dart:math';
import 'package:arena/engines/game.dart';
import 'package:flutter_test/flutter_test.dart';

Json game([bool shah = false, int target = 11]) => start(
  ['الف', 'ب'],
  {
    'players': 3,
    'shah': shah,
    'target': target,
    'cards': {resetCard: 1, 'آنتن': 2, 'سفارشی': 1},
  },
);
Json act(Json s, String op, [int i = 0, int v = 0, String c = '']) =>
    move(s, op, i, value: v, card: c, now: 123);
void main() {
  test('independent stock, hand counters and configurable match point', () {
    var s = game(false, 7);
    expect(s['stock'][0], s['stock'][1]);
    expect(s.point, 6);
    expect(s.quota, 3);
    s = act(s, 'replay');
    s = act(s, 'role', 1);
    s = act(s, 'replay', 1);
    s = act(s, 'role', 0);
    s = act(s, 'use', 0, 0, resetCard);
    expect(s['used'], [0, 1]);
    expect(s['scores'], [0, 0]);
    expect(s['stock'][0][resetCard], 0);
    for (final c in ['آنتن', 'آنتن', 'سفارشی']) {
      s = act(s, 'use', 0, 0, c);
    }
    expect(s['stock'][1]['آنتن'], 2);
    expect(() => act(s, 'use', 0, 0, 'آنتن'), throwsStateError);
    s = act(s, 'hand');
    expect(s['used'], [0, 0]);
    s = act(s, 'correct', 0, 6);
    expect(s.quota, 6);
    for (int i = 0; i < 6; i++) {
      s = act(s, 'replay');
    }
    expect(() => act(s, 'replay'), throwsStateError);
    s = act(s, 'correct', 0, 5);
    s = act(act(s, 'hand'), 'hand');
    expect(s['winner'], 0);
  });
  test('cube order, role, duplicate, accept, reject and boundary', () {
    var s = game(true, 21);
    expect(s['tokens'], [0, 0]);
    expect(() => act(s, 'raise', 0, 2), throwsStateError);
    for (final v in [2, 4, 6]) {
      final i = v == 4 ? 0 : 1;
      s = act(s, 'raise', i, v);
      expect(() => act(s, 'raise', i, v), throwsStateError);
      expect(() => act(s, 'accept', i), throwsStateError);
    }
    expect(s['tokens'], [2, 4]);
    expect(s.nextCube, 0);
    final rejected = act(s, 'reject');
    expect(rejected.holder, 1);
    expect(rejected.high, 0);
    expect(rejected.offer, 0);
    s = act(act(s, 'accept'), 'hand', 1);
    expect(s.high, 6);
    expect(s['cube'], 1);
    for (int score = 1; score <= 20; score++) {
      var a = act(game(true, 21), 'correct', 1, score);
      for (final v in [2, 4, 6]) {
        expect(a.canRaise(a.proposer, v), score + v <= 20);
        if (score + v > 20) {
          expect(() => act(a, 'raise', a.proposer, v), throwsStateError);
          break;
        }
        a = act(a, 'raise', a.proposer, v);
      }
    }
  });
  test('market pending and dynamic cancellation', () {
    var s = game(true, 21);
    expect(() => act(s, 'use', 1, 0, 'صندوقی'), throwsStateError);
    for (int i = 0; i < 2; i++) {
      s = act(
        act(act(s, 'raise', s.proposer, 2), 'raise', s.holder, 4),
        'reject',
        1 - s.holder,
      );
    }
    expect(s['tokens'], [4, 4]);
    expect(() => act(s, 'use', 1, 0, counter), throwsStateError);
    s = act(s, 'use', 0, 0, 'صندوقی');
    expect(s.price(1, counter), 4);
    expect(() => act(s, 'use', 0, 0, counter), throwsStateError);
    expect(act(s, 'resolve').price(1, counter), null);
    s = act(s, 'use', 1, 0, counter);
    expect(s['pending'], null);
    expect(s['tokens'], [1, 0]);
    expect(() => act(s, 'use', 1, 0, counter), throwsStateError);
  });
  test('final requires adjudication, retention or duel', () {
    var s = act(game(true), 'correct', 1, 10);
    expect(s.closed, false);
    expect(() => act(s, 'hand'), throwsStateError);
    s = act(s, 'role', 1);
    expect(act(s, 'hand', 1)['winner'], 1);
    expect(act(s, 'hand')['duel'], true);
  });
  test('duel early win and sudden death with equal opportunities', () {
    for (final n in [3, 4, 5]) {
      final d = Duel(2, n);
      while (d.winner == null) {
        d.play(d.current, d.current == 0);
      }
      expect(d.winner, 0);
      expect(d.turns.reduce((a, b) => a + b), lessThan(n * 2));
      final tie = Duel(2, n);
      for (int i = 0; i < 2 * n; i++) {
        tie.play(tie.current, false);
      }
      expect(tie.sudden, true);
      tie.play(0, true);
      expect(tie.winner, null);
      tie.play(1, false);
      expect(tie.winner, 0);
    }
    for (final k in [3, 4]) {
      final m = Duel(k, 1);
      for (int i = 0; i < k; i++) {
        m.play(i, i < 2);
      }
      expect(m.eligible, [0, 1]);
      m.play(0, false);
      m.play(1, true);
      expect(m.winner, 1);
    }
  });
  test('random legal games preserve token and score invariants', () {
    final r = Random(32);
    for (int j = 0; j < 100; j++) {
      var s = game(true, 21);
      while (!s.closed && !s['duel']) {
        if (r.nextBool() && s.canRaise(s.proposer, 2)) {
          s = act(s, 'raise', s.proposer, 2);
          s = act(s, 'accept', s.responder);
        }
        s = act(s, 'hand', r.nextInt(2));
        expect(s.high, lessThanOrEqualTo(s.closed ? 21 : 20));
        expect(List<int>.from(s['tokens']).every((v) => v >= 0), true);
      }
    }
  });
}
