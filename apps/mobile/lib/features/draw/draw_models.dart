import '../committees/committee_models.dart';

/// One name on the wheel: [eligible] may win, [unpaid] has no payment this round.
class PoolEntry {
  const PoolEntry({required this.shareId, required this.label, required this.eligible, required this.unpaid});
  final String shareId;
  final String label;
  final bool eligible;
  final bool unpaid;

  factory PoolEntry.fromJson(Map<String, dynamic> j) => PoolEntry(
    shareId: j['share_id'] as String,
    label: j['label'] as String,
    eligible: j['eligible'] as bool? ?? false,
    unpaid: j['unpaid'] as bool? ?? false,
  );
}

/// A draw that a manager cancelled, kept as history.
class CancelledDraw {
  const CancelledDraw({
    required this.roundId,
    required this.winnerShareId,
    required this.drawnAt,
    required this.cancelledAt,
    required this.reason,
    required this.eligibleShareIds,
  });
  final String roundId;
  final String? winnerShareId;
  final DateTime? drawnAt;
  final DateTime cancelledAt;
  final String reason;
  final List<String> eligibleShareIds;

  factory CancelledDraw.fromJson(Map<String, dynamic> j) => CancelledDraw(
    roundId: j['round_id'] as String,
    winnerShareId: j['winner_share_id'] as String?,
    drawnAt: j['drawn_at'] == null ? null : DateTime.parse(j['drawn_at'] as String).toUtc(),
    cancelledAt: DateTime.parse(j['cancelled_at'] as String).toUtc(),
    reason: j['reason'] as String? ?? '',
    eligibleShareIds: [for (final e in (j['eligible_share_ids'] as List?) ?? const []) e as String],
  );
}

/// Why a draw can or cannot run now, checked in the server's order.
enum DrawGate {
  ready,
  blocked,
  notRunning,
  notNext,
  tooEarly,
  noEligible,
  drawn;

  String get reasonKey => this == ready ? '' : 'draw.gate.$name';
}

/// What the live rounds channel reports.
sealed class RoundUpdate {
  const RoundUpdate();
}

/// The channel reached SUBSCRIBED (first join or a rejoin): changes made before it may have
/// been missed, so read the rounds again. Not const: every join is a new value, so a rejoin is
/// not filtered out as equal to the last one.
class RoundsJoined extends RoundUpdate {
  RoundsJoined();
}

/// A round row changed on the server.
class RoundChanged extends RoundUpdate {
  const RoundChanged(this.round);
  final RoundLite round;
}
