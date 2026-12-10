import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/draw/draw_models.dart';
import 'package:draw_manager/features/draw/draw_logic.dart';

RoundLite round(int n, {String status = 'upcoming', DateTime? date, DateTime? drawnAt, int cancel = 0}) => RoundLite(
  id: 'r$n',
  number: n,
  scheduledDate: date ?? DateTime(2027, 1, 10),
  status: status,
  drawnAt: drawnAt,
  cancelCount: cancel,
);

double norm(double a) {
  final t = 2 * math.pi;
  var x = a % t;
  if (x > math.pi) x -= t;
  return x;
}

void main() {
  test('dhakaToday adds six hours', () {
    expect(dhakaToday(DateTime.utc(2027, 1, 9, 18, 30)), DateTime(2027, 1, 10));
    expect(dhakaToday(DateTime.utc(2027, 1, 9, 17, 59)), DateTime(2027, 1, 9));
  });

  test('currentRound is the lowest upcoming number', () {
    final rs = [round(3), round(1, status: 'drawn'), round(2)];
    expect(currentRound(rs)!.number, 2);
    expect(currentRound([round(1, status: 'drawn')]), isNull);
  });

  group('drawGate', () {
    final today = DateTime(2027, 1, 10);
    DrawGate gate(
      RoundLite r,
      List<RoundLite> rs, {
      CommitteeStatus status = CommitteeStatus.running,
      bool blocked = false,
      int eligible = 3,
      DateTime? t,
    }) => drawGate(round: r, rounds: rs, status: status, blocked: blocked, eligibleCount: eligible, today: t ?? today);

    final r1 = round(1), r2 = round(2);
    test('ready', () => expect(gate(r1, [r1, r2]), DrawGate.ready));
    test('blocked wins over tooEarly', () {
      expect(gate(r1, [r1], blocked: true, t: DateTime(2027, 1, 1)), DrawGate.blocked);
    });
    test('notRunning', () => expect(gate(r1, [r1], status: CommitteeStatus.setup), DrawGate.notRunning));
    test('drawn', () {
      final d = round(1, status: 'drawn');
      expect(gate(d, [d, r2]), DrawGate.drawn);
    });
    test('notNext', () => expect(gate(r2, [r1, r2]), DrawGate.notNext));
    test('tooEarly', () => expect(gate(r1, [r1], t: DateTime(2027, 1, 9)), DrawGate.tooEarly));
    test('noEligible', () => expect(gate(r1, [r1], eligible: 0), DrawGate.noEligible));
    test('reasonKey', () {
      expect(DrawGate.ready.reasonKey, '');
      expect(DrawGate.tooEarly.reasonKey, 'draw.gate.tooEarly');
    });
  });

  group('canCancel', () {
    final now = DateTime.utc(2027, 1, 10, 12);
    test('23h59m ago', () {
      final r = round(1, status: 'drawn', drawnAt: now.subtract(const Duration(hours: 23, minutes: 59)));
      expect(canCancel(r, [r], now), isTrue);
    });
    test('24h', () {
      final r = round(1, status: 'drawn', drawnAt: now.subtract(const Duration(hours: 24)));
      expect(canCancel(r, [r], now), isFalse);
    });
    test('already cancelled once', () {
      final r = round(1, status: 'drawn', drawnAt: now.subtract(const Duration(hours: 1)), cancel: 1);
      expect(canCancel(r, [r], now), isFalse);
    });
    test('next round drawn', () {
      final r = round(1, status: 'drawn', drawnAt: now.subtract(const Duration(hours: 1)));
      final n = round(2, status: 'drawn', drawnAt: now);
      expect(canCancel(r, [r, n], now), isFalse);
    });
    test('not drawn', () => expect(canCancel(round(1), [round(1)], now), isFalse));
  });

  group('wheelTarget', () {
    test('lands inside the winner segment', () {
      for (final n in [2, 5, 13, 40]) {
        final sweep = segmentSweep(n);
        for (var i = 0; i < n; i++) {
          final t = wheelTarget(segments: n, winnerIndex: i, seed: 'round-$i');
          expect(norm((i + 0.5) * sweep + t).abs(), lessThanOrEqualTo(0.3 * sweep + 1e-9), reason: 'n=$n i=$i');
          expect(t, greaterThanOrEqualTo(2 * math.pi * 5));
        }
      }
    });
    test('deterministic', () {
      expect(
        wheelTarget(segments: 7, winnerIndex: 3, seed: 'abc'),
        wheelTarget(segments: 7, winnerIndex: 3, seed: 'abc'),
      );
    });
    test('segmentSweep', () => expect(segmentSweep(4), closeTo(math.pi / 2, 1e-12)));
  });
}
