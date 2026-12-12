import 'package:supabase_flutter/supabase_flutter.dart';

import '../committees/committee_repository.dart' show compareShareLabels;
import 'kisti_models.dart';

/// The raw queries behind the repository; faked in tests.
abstract class KistiRemote {
  /// rpc `round_payment_status`: share_id, label, member_id, paid.
  Future<List<Map<String, dynamic>>> roundStatus(String roundId);

  /// `payments_public` (every member may read): id, share_id, paid_on, method, for_date.
  Future<List<Map<String, dynamic>>> publicPayments(String roundId);

  /// `payments_public` rows (for_date) of one share whose for_date is in [from]..[to].
  Future<List<Map<String, dynamic>>> shareDayRows(String shareId, DateTime from, DateTime to);

  /// `payments` (RLS: manager or the share's owner only): id, share_id, txn_id, note.
  Future<List<Map<String, dynamic>>> privatePayments(String roundId);

  /// [publicPayments] of [roundId] whose for_date is [day] (daily committees; at most one per share).
  Future<List<Map<String, dynamic>>> dayPublicPayments(String roundId, DateTime day);

  /// [privatePayments] of [roundId] whose for_date is [day].
  Future<List<Map<String, dynamic>>> dayPrivatePayments(String roundId, DateTime day);

  /// rpc `round_paid_days`: share_id, paid_days (distinct paid days in the round's period; unpaid shares left out).
  Future<List<Map<String, dynamic>>> paidDays(String roundId);

  Future<List<Map<String, dynamic>>> paymentLog(String committeeId, {int limit = 200});

  Future<dynamic> rpc(String fn, Map<String, dynamic> params);
}

class SupabaseKistiRemote implements KistiRemote {
  SupabaseKistiRemote(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Map<String, dynamic>>> roundStatus(String roundId) async =>
      ((await _c.rpc('round_payment_status', params: {'p_round': roundId})) as List).cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> publicPayments(String roundId) async =>
      ((await _c.from('payments_public').select('id, share_id, paid_on, method, for_date').eq('round_id', roundId))
              as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> shareDayRows(String shareId, DateTime from, DateTime to) async =>
      ((await _c
                  .from('payments_public')
                  .select('for_date')
                  .eq('share_id', shareId)
                  .gte('for_date', _day(from))
                  .lte('for_date', _day(to)))
              as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> privatePayments(String roundId) async =>
      ((await _c.from('payments').select('id, share_id, txn_id, note').eq('round_id', roundId)) as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> dayPublicPayments(String roundId, DateTime day) async =>
      ((await _c
                  .from('payments_public')
                  .select('id, share_id, paid_on, method, for_date')
                  .eq('round_id', roundId)
                  .eq('for_date', _day(day)))
              as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> dayPrivatePayments(String roundId, DateTime day) async =>
      ((await _c
                  .from('payments')
                  .select('id, share_id, txn_id, note')
                  .eq('round_id', roundId)
                  .eq('for_date', _day(day)))
              as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> paidDays(String roundId) async =>
      ((await _c.rpc('round_paid_days', params: {'p_round': roundId})) as List).cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> paymentLog(String committeeId, {int limit = 200}) async =>
      ((await _c
                  .from('payment_log')
                  .select('action, round_id, share_id, amount, paid_on, old_paid_on, method, actor_id, at, for_date')
                  .eq('committee_id', committeeId)
                  .order('at', ascending: false)
                  .limit(limit))
              as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) => _c.rpc(fn, params: params);
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Local midnight of [d]'s calendar date, so dates compare and subtract as whole days.
DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

String? _blankToNull(String? s) {
  final t = s?.trim();
  return t == null || t.isEmpty ? null : t;
}

class KistiRepository {
  KistiRepository(this._remote);

  factory KistiRepository.forClient(SupabaseClient client) => KistiRepository(SupabaseKistiRemote(client));

  final KistiRemote _remote;

  /// [myMemberId]'s shares first, then by label.
  static int Function(T, T) _mineFirst<T>(String? myMemberId, String Function(T) member, String Function(T) label) =>
      (a, b) {
        if (myMemberId != null) {
          final am = member(a) == myMemberId, bm = member(b) == myMemberId;
          if (am != bm) return am ? -1 : 1;
        }
        return compareShareLabels(label(a), label(b));
      };

  /// Who paid this round. Shares of [myMemberId] come first, then by label.
  Future<List<ShareKisti>> roundKisti(String roundId, {String? myMemberId}) async {
    final (status, public, private) = await (
      _remote.roundStatus(roundId),
      _remote.publicPayments(roundId),
      _remote.privatePayments(roundId),
    ).wait;
    final pubByShare = {for (final p in public) p['share_id'] as String: p};
    final privById = {for (final p in private) p['id'] as String: p};

    final list = [
      for (final r in status)
        () {
          final shareId = r['share_id'] as String;
          final pub = pubByShare[shareId];
          PaymentInfo? payment;
          if (pub != null) {
            final id = pub['id'] as String;
            final priv = privById[id];
            payment = PaymentInfo(
              id: id,
              paidOn: DateTime.parse(pub['paid_on'] as String),
              method: PayMethod.parse(pub['method'] as String?) ?? PayMethod.other,
              txnId: priv?['txn_id'] as String?,
              note: priv?['note'] as String?,
            );
          }
          return ShareKisti(
            shareId: shareId,
            label: r['label'] as String,
            memberId: r['member_id'] as String,
            paid: r['paid'] as bool,
            payment: payment,
          );
        }(),
    ];
    list.sort(_mineFirst(myMemberId, (k) => k.memberId, (k) => k.label));
    return list;
  }

  /// Daily committee: each name on [day], with its paid days in the period [from]..[to] of [roundId].
  /// Only [day]'s payments are read; paid days are counted on the server (`round_paid_days`), so no
  /// read can hit PostgREST's 1000-row cap.
  Future<List<DayKisti>> dayKisti({
    required String roundId,
    required DateTime day,
    required DateTime from,
    required DateTime to,
    String? myMemberId,
  }) async {
    final chosen = _dateOnly(day), first = _dateOnly(from), last = _dateOnly(to);
    final (status, public, private, counts) = await (
      _remote.roundStatus(roundId),
      _remote.dayPublicPayments(roundId, chosen),
      _remote.dayPrivatePayments(roundId, chosen),
      _remote.paidDays(roundId),
    ).wait;
    final privById = {for (final p in private) p['id'] as String: p};
    final onDay = {for (final p in public) p['share_id'] as String: p};
    final paidDays = {for (final c in counts) c['share_id'] as String: (c['paid_days'] as num).toInt()};
    // Counted in UTC so a daylight-saving jump in the phone's zone cannot lose a day.
    final totalDays =
        DateTime.utc(
          last.year,
          last.month,
          last.day,
        ).difference(DateTime.utc(first.year, first.month, first.day)).inDays +
        1;
    final list = [
      for (final r in status)
        () {
          final shareId = r['share_id'] as String;
          final pub = onDay[shareId];
          PaymentInfo? payment;
          if (pub != null) {
            final id = pub['id'] as String;
            final priv = privById[id];
            payment = PaymentInfo(
              id: id,
              paidOn: DateTime.parse(pub['paid_on'] as String),
              method: PayMethod.parse(pub['method'] as String?) ?? PayMethod.other,
              txnId: priv?['txn_id'] as String?,
              note: priv?['note'] as String?,
              forDate: chosen,
            );
          }
          return DayKisti(
            shareId: shareId,
            label: r['label'] as String,
            memberId: r['member_id'] as String,
            paid: pub != null,
            payment: payment,
            paidDays: paidDays[shareId] ?? 0,
            totalDays: totalDays,
          );
        }(),
    ];
    list.sort(_mineFirst(myMemberId, (k) => k.memberId, (k) => k.label));
    return list;
  }

  /// Days in [from]..[to] that [shareId] has paid.
  Future<Set<DateTime>> shareDays({required String shareId, required DateTime from, required DateTime to}) async => {
    for (final r in await _remote.shareDayRows(shareId, from, to))
      if (r['for_date'] != null) DateTime.parse(r['for_date'] as String),
  };

  /// Records every unpaid day of [from]..[to] for one share; returns how many were written.
  Future<int> recordDays({
    required String shareId,
    required DateTime from,
    required DateTime to,
    required DateTime paidOn,
    required PayMethod method,
    String? txn,
    String? note,
  }) async => ((await _remote.rpc('record_payment_days', {
    'p_share': shareId,
    'p_from': _day(from),
    'p_to': _day(to),
    'p_paid_on': _day(paidOn),
    'p_method': method.wire,
    'p_txn': _blankToNull(txn),
    'p_note': _blankToNull(note),
  })) as num).toInt();

  /// Records [day] for several shares; returns how many were written (already paid ones are skipped).
  Future<int> recordDayBulk({
    required String committeeId,
    required DateTime day,
    required List<String> shareIds,
    required DateTime paidOn,
    required PayMethod method,
  }) async => ((await _remote.rpc('record_day_bulk', {
    'p_committee': committeeId,
    'p_day': _day(day),
    'p_shares': shareIds,
    'p_paid_on': _day(paidOn),
    'p_method': method.wire,
  })) as num).toInt();

  Future<String> recordPayment({
    required String roundId,
    required String shareId,
    required DateTime paidOn,
    required PayMethod method,
    String? txn,
    String? note,
  }) async => (await _remote.rpc('record_payment', {
    'p_round': roundId,
    'p_share': shareId,
    'p_paid_on': _day(paidOn),
    'p_method': method.wire,
    'p_txn': _blankToNull(txn),
    'p_note': _blankToNull(note),
  })) as String;

  Future<int> recordBulk({
    required String roundId,
    required List<String> shareIds,
    required DateTime paidOn,
    required PayMethod method,
  }) async => ((await _remote.rpc('record_payments_bulk', {
    'p_round': roundId,
    'p_shares': shareIds,
    'p_paid_on': _day(paidOn),
    'p_method': method.wire,
  })) as num).toInt();

  Future<void> updatePayment({
    required String paymentId,
    required DateTime paidOn,
    required PayMethod method,
    String? txn,
    String? note,
  }) async {
    await _remote.rpc('update_payment', {
      'p_payment': paymentId,
      'p_paid_on': _day(paidOn),
      'p_method': method.wire,
      'p_txn': _blankToNull(txn),
      'p_note': _blankToNull(note),
    });
  }

  Future<void> deletePayment(String paymentId) async {
    await _remote.rpc('delete_payment', {'p_payment': paymentId});
  }

  Future<List<PaymentLogEntry>> paymentLog(String committeeId) async => [
    for (final r in await _remote.paymentLog(committeeId)) PaymentLogEntry.fromJson(r),
  ];
}
