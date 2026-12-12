import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../committees/committee_models.dart';
import '../committees/committee_repository.dart' show compareShareLabels;
import '../kisti/kisti_models.dart';
import 'draw_models.dart';

/// Put on the [DrawRemote.roundUpdates] stream when the channel reaches SUBSCRIBED.
const roundsJoinedRecord = <String, dynamic>{'__joined': true};

/// The raw calls behind the repository; faked in tests.
abstract class DrawRemote {
  /// rpc `draw_preview`: share_id, label, eligible, unpaid, unpaid_days.
  Future<List<Map<String, dynamic>>> preview(String roundId);

  Future<List<Map<String, dynamic>>> cancelledDraws(String committeeId);

  /// Realtime UPDATEs of this committee's rounds (`newRecord`), plus [roundsJoinedRecord]
  /// each time the channel reaches SUBSCRIBED. Cancelling the subscription removes the channel.
  Stream<Map<String, dynamic>> roundUpdates(String committeeId);

  Future<dynamic> rpc(String fn, Map<String, dynamic> params);
}

class SupabaseDrawRemote implements DrawRemote {
  SupabaseDrawRemote(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Map<String, dynamic>>> preview(String roundId) async =>
      ((await _c.rpc('draw_preview', params: {'p_round': roundId})) as List).cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> cancelledDraws(String committeeId) async =>
      ((await _c
                  .from('cancelled_draws')
                  .select('round_id, winner_share_id, drawn_at, cancelled_at, reason, eligible_share_ids')
                  .eq('committee_id', committeeId)
                  .order('cancelled_at', ascending: false))
              as List)
          .cast<Map<String, dynamic>>();

  @override
  Stream<Map<String, dynamic>> roundUpdates(String committeeId) {
    late final StreamController<Map<String, dynamic>> ctrl;
    RealtimeChannel? channel;
    ctrl = StreamController<Map<String, dynamic>>(
      onListen: () {
        channel = _c
            .channel('rounds:$committeeId')
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'rounds',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'committee_id',
                value: committeeId,
              ),
              callback: (payload) {
                if (!ctrl.isClosed) ctrl.add(payload.newRecord);
              },
            )
            .subscribe((status, _) {
              if (status == RealtimeSubscribeStatus.subscribed && !ctrl.isClosed) ctrl.add(roundsJoinedRecord);
            });
      },
      onCancel: () async {
        final ch = channel;
        channel = null;
        if (ch != null) await _c.removeChannel(ch);
      },
    );
    return ctrl.stream;
  }

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) => _c.rpc(fn, params: params);
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class DrawRepository {
  DrawRepository(this._remote);

  factory DrawRepository.forClient(SupabaseClient client) => DrawRepository(SupabaseDrawRemote(client));

  final DrawRemote _remote;

  Future<List<PoolEntry>> preview(String roundId) async =>
      [for (final r in await _remote.preview(roundId)) PoolEntry.fromJson(r)]
        ..sort((a, b) => compareShareLabels(a.label, b.label));

  /// Runs the draw on the server; returns the winning share id.
  Future<String> drawRound(String roundId) async => (await _remote.rpc('draw_round', {'p_round': roundId})) as String;

  Future<void> cancelDraw(String roundId, String reason) async {
    await _remote.rpc('cancel_draw', {'p_round': roundId, 'p_reason': reason.trim()});
  }

  Future<void> setRoundDate(String roundId, DateTime date) async {
    await _remote.rpc('set_round_date', {'p_round': roundId, 'p_date': _day(date)});
  }

  /// rpc `round_collected`: one row.
  Future<RoundCollected> collected(String roundId) async {
    final rows = (await _remote.rpc('round_collected', {'p_round': roundId})) as List;
    if (rows.isEmpty) throw const AppException('NOT_FOUND');
    return RoundCollected.fromJson((rows.first as Map).cast<String, dynamic>());
  }

  /// Daily committees: changes an upcoming round's pot.
  Future<void> setRoundPot(String roundId, int amount) async {
    await _remote.rpc('set_round_pot', {'p_round': roundId, 'p_amount': amount});
  }

  Future<void> markPayout(String roundId, PayMethod method, DateTime on) async {
    await _remote.rpc('mark_payout', {'p_round': roundId, 'p_method': method.wire, 'p_on': _day(on)});
  }

  Future<void> transferShare(String shareId, String toMemberId) async {
    await _remote.rpc('transfer_share', {'p_share': shareId, 'p_to_member': toMemberId});
  }

  Future<List<CancelledDraw>> cancelledDraws(String committeeId) async => [
    for (final r in await _remote.cancelledDraws(committeeId)) CancelledDraw.fromJson(r),
  ];

  Stream<RoundUpdate> roundUpdates(String committeeId) => _remote.roundUpdates(committeeId).map(
        (m) => m['__joined'] == true ? RoundsJoined() : RoundChanged(RoundLite.fromJson(m)),
      );
}
