import 'dart:math' as math;

import '../committees/committee_models.dart';
import 'draw_models.dart';

/// Today in Asia/Dhaka (UTC+6) as a local-midnight date.
DateTime dhakaToday(DateTime nowUtc) {
  final n = nowUtc.toUtc().add(const Duration(hours: 6));
  return DateTime(n.year, n.month, n.day);
}

/// The upcoming round with the smallest number.
RoundLite? currentRound(List<RoundLite> rounds) {
  RoundLite? best;
  for (final r in rounds) {
    if (r.status != 'upcoming') continue;
    if (best == null || r.number < best.number) best = r;
  }
  return best;
}

DrawGate drawGate({
  required RoundLite round,
  required List<RoundLite> rounds,
  required CommitteeStatus status,
  required bool blocked,
  required int eligibleCount,
  required DateTime today,
}) {
  if (blocked) return DrawGate.blocked;
  if (status != CommitteeStatus.running) return DrawGate.notRunning;
  if (round.isDrawn) return DrawGate.drawn;
  if (currentRound(rounds)?.id != round.id) return DrawGate.notNext;
  final date = round.scheduledDate;
  if (date != null && date.isAfter(today)) return DrawGate.tooEarly;
  if (eligibleCount == 0) return DrawGate.noEligible;
  return DrawGate.ready;
}

/// A draw can be undone once, within 24h, while no later round is drawn.
bool canCancel(RoundLite r, List<RoundLite> rounds, DateTime nowUtc) {
  final at = r.drawnAt;
  if (!r.isDrawn || at == null || r.cancelCount != 0) return false;
  if (rounds.any((o) => o.number > r.number && o.isDrawn)) return false;
  return nowUtc.difference(at) < const Duration(hours: 24);
}

double segmentSweep(int n) => 2 * math.pi / n;

/// FNV-1a over UTF-16 code units; stable across platforms and runs.
int _fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
  }
  return h;
}

/// Clockwise rotation (radians) that puts the winner segment under the top pointer.
double wheelTarget({required int segments, required int winnerIndex, required String seed, int turns = 6}) {
  final sweep = segmentSweep(segments);
  final jitter = ((_fnv1a(seed) % 1000) / 1000 - 0.5) * 0.6 * sweep;
  return 2 * math.pi * turns - (winnerIndex + 0.5) * sweep + jitter;
}
