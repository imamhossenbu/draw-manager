import 'package:supabase_flutter/supabase_flutter.dart';

import '../committees/committee_repository.dart' show compareShareLabels;
import 'kisti_models.dart';

/// The raw queries behind the repository; faked in tests.
abstract class KistiRemote {
  /// rpc `round_payment_status`: share_id, label, member_id, paid.
  Future<List<Map<String, dynamic>>> roundStatus(String roundId);

  /// `payments_public` (every member may read): id, share_id, paid_on, method.
  Future<List<Map<String, dynamic>>> publicPayments(String roundId);

  /// `payments` (RLS: manager or the share's owner only): id, share_id, txn_id, note.
  Future<List<Map<String, dynamic>>> privatePayments(String roundId);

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
      ((await _c.from('payments_public').select('id, share_id, paid_on, method').eq('round_id', roundId)) as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> privatePayments(String roundId) async =>
      ((await _c.from('payments').select('id, share_id, txn_id, note').eq('round_id', roundId)) as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> paymentLog(String committeeId, {int limit = 200}) async => ((await _c
              .from('payment_log')
              .select('action, round_id, share_id, amount, paid_on, old_paid_on, method, actor_id, at')
              .eq('committee_id', committeeId)
              .order('at', ascending: false)
              .limit(limit)) as List)
      .cast<Map<String, dynamic>>();

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) => _c.rpc(fn, params: params);
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String? _blankToNull(String? s) {
  final t = s?.trim();
  return t == null || t.isEmpty ? null : t;
}

class KistiRepository {
  KistiRepository(this._remote);

  factory KistiRepository.forClient(SupabaseClient client) => KistiRepository(SupabaseKistiRemote(client));

  final KistiRemote _remote;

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
    list.sort((a, b) {
      if (myMemberId != null) {
        final am = a.memberId == myMemberId, bm = b.memberId == myMemberId;
        if (am != bm) return am ? -1 : 1;
      }
      return compareShareLabels(a.label, b.label);
    });
    return list;
  }

  Future<String> recordPayment({
    required String roundId,
    required String shareId,
    required DateTime paidOn,
    required PayMethod method,
    String? txn,
    String? note,
  }) async =>
      (await _remote.rpc('record_payment', {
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
  }) async =>
      ((await _remote.rpc('record_payments_bulk', {
        'p_round': roundId,
        'p_shares': shareIds,
        'p_paid_on': _day(paidOn),
        'p_method': method.wire,
      })) as num)
          .toInt();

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

  Future<List<PaymentLogEntry>> paymentLog(String committeeId) async =>
      [for (final r in await _remote.paymentLog(committeeId)) PaymentLogEntry.fromJson(r)];
}
