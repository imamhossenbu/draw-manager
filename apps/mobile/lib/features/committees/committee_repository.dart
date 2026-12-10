import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import 'committee_models.dart';

/// The raw queries behind the repository; faked in tests.
abstract class CommitteeRemote {
  /// My own committee_members rows (pending/approved) with the committee embedded.
  Future<List<Map<String, dynamic>>> myMemberRows();
  Future<List<Map<String, dynamic>>> sharesFor(List<String> committeeIds);
  Future<List<Map<String, dynamic>>> roundsFor(List<String> committeeIds);

  /// `create_committee`; returns the new committee id.
  Future<String> createCommittee(Map<String, dynamic> params);

  /// `preview_join_code`; the table's rows (one when the code is valid).
  Future<List<Map<String, dynamic>>> previewJoinCode(String code);
  Future<void> requestJoin(String code);

  /// One committee row, or null when it does not exist or RLS hides it.
  Future<Map<String, dynamic>?> committeeRow(String id);

  /// My own committee_members row there, or null.
  Future<Map<String, dynamic>?> myMemberRow(String committeeId);

  /// Approved members with their `shares` embedded.
  Future<List<Map<String, dynamic>>> memberRows(String committeeId);

  /// `pending_join_requests` (manager only); the rows.
  Future<List<Map<String, dynamic>>> pendingRequests(String committeeId);
}

class SupabaseCommitteeRemote implements CommitteeRemote {
  SupabaseCommitteeRemote(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Map<String, dynamic>>> myMemberRows() async {
    final uid = _c.auth.currentUser?.id;
    if (uid == null) return const [];
    final rows = await _c
        .from('committee_members')
        .select('id, committee_id, role, status, committees(id, name, status, is_blocked, archived_by_manager)')
        .eq('user_id', uid)
        .inFilter('status', ['pending', 'approved'])
        .order('requested_at', ascending: false);
    return (rows as List).cast<Map<String, dynamic>>();
  }

  @override
  Future<List<Map<String, dynamic>>> sharesFor(List<String> ids) async =>
      ((await _c.from('shares').select('id, committee_id, member_id').inFilter('committee_id', ids)) as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> roundsFor(List<String> ids) async => ((await _c
              .from('rounds')
              .select('committee_id, ${RoundLite.columns}')
              .inFilter('committee_id', ids)) as List)
      .cast<Map<String, dynamic>>();

  @override
  Future<String> createCommittee(Map<String, dynamic> params) async =>
      (await _c.rpc('create_committee', params: params)) as String;

  @override
  Future<List<Map<String, dynamic>>> previewJoinCode(String code) async =>
      ((await _c.rpc('preview_join_code', params: {'p_code': code})) as List).cast<Map<String, dynamic>>();

  @override
  Future<void> requestJoin(String code) async {
    await _c.rpc('request_join', params: {'p_code': code});
  }

  @override
  Future<Map<String, dynamic>?> committeeRow(String id) =>
      _c.from('committees').select(Committee.columns).eq('id', id).maybeSingle();

  @override
  Future<Map<String, dynamic>?> myMemberRow(String committeeId) async {
    final uid = _c.auth.currentUser?.id;
    if (uid == null) return null;
    return _c
        .from('committee_members')
        .select('id, role, status')
        .eq('committee_id', committeeId)
        .eq('user_id', uid)
        .maybeSingle();
  }

  @override
  Future<List<Map<String, dynamic>>> memberRows(String committeeId) async => ((await _c
              .from('committee_members')
              .select('${Member.columns}, shares(id, member_id, label)')
              .eq('committee_id', committeeId)
              .eq('status', 'approved')) as List)
      .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> pendingRequests(String committeeId) async =>
      ((await _c.rpc('pending_join_requests', params: {'p_committee': committeeId})) as List)
          .cast<Map<String, dynamic>>();
}

/// Share labels end in Bangla (or Latin) digits: "রহিম-২" must come before "রহিম-১০".
/// Compares the part before the numeric suffix, then the suffix as a number (none = 0).
int compareShareLabels(String a, String b) {
  final (baseA, nA) = _splitLabel(a);
  final (baseB, nB) = _splitLabel(b);
  final c = baseA.compareTo(baseB);
  return c != 0 ? c : nA.compareTo(nB);
}

(String, int) _splitLabel(String label) {
  final m = RegExp(r'^(.*?)-?([0-9০-৯]+)$').firstMatch(label);
  if (m == null) return (label, 0);
  final n = int.tryParse(m[2]!.split('').map((c) {
    final i = '০১২৩৪৫৬৭৮৯'.indexOf(c);
    return i >= 0 ? '$i' : c;
  }).join());
  return n == null ? (label, 0) : (m[1]!, n);
}

class CommitteeRepository {
  CommitteeRepository(this._remote);

  factory CommitteeRepository.forClient(SupabaseClient client) => CommitteeRepository(SupabaseCommitteeRemote(client));

  final CommitteeRemote _remote;

  /// Home list: at most three round-trips regardless of how many committees there are.
  /// Rejected requests are not listed (the committee row is unreadable after rejection);
  /// a committee the manager archived is hidden only from that manager.
  Future<List<CommitteeCard>> myCommittees() async {
    final rows = (await _remote.myMemberRows()).where((r) {
      final status = r['status'];
      if (status != 'approved' && status != 'pending') return false;
      final c = r['committees'];
      if (c is! Map) return false;
      return !(r['role'] == 'manager' && c['archived_by_manager'] == true);
    }).toList();

    final approvedIds = [
      for (final r in rows)
        if (r['status'] == 'approved') r['committee_id'] as String,
    ];
    var shares = const <Map<String, dynamic>>[];
    var rounds = const <Map<String, dynamic>>[];
    if (approvedIds.isNotEmpty) {
      final res = await Future.wait([_remote.sharesFor(approvedIds), _remote.roundsFor(approvedIds)]);
      shares = res[0];
      rounds = res[1];
    }

    return [
      for (final r in rows)
        CommitteeCard.fromRow({
          ...r,
          if (r['status'] == 'approved') ...{
            'shares': shares.where((s) => s['committee_id'] == r['committee_id']).toList(),
            'rounds': rounds.where((s) => s['committee_id'] == r['committee_id']).toList(),
          },
        }),
    ];
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<String> createCommittee({
    required String name,
    required int installment,
    required Cadence cadence,
    required int cadenceValue,
    required DateTime firstDraw,
    required UnpaidRule unpaidRule,
  }) =>
      _remote.createCommittee({
        'p_name': name.trim(),
        'p_installment': installment,
        'p_cadence': cadence.wire,
        'p_cadence_value': cadenceValue,
        'p_first_draw': _ymd(firstDraw),
        'p_unpaid_rule': unpaidRule.name,
      });

  /// The code is normalized here, so every caller (typed or scanned) sends the same form.
  Future<JoinPreview> previewJoinCode(String code) async {
    final rows = await _remote.previewJoinCode(normalizeJoinCode(code));
    if (rows.isEmpty) throw const AppException('INVALID_CODE');
    return JoinPreview.fromRow(rows.first);
  }

  Future<void> requestJoin(String code) => _remote.requestJoin(normalizeJoinCode(code));

  /// Throws NOT_FOUND when the row is missing (a rejected user's committee is hidden by RLS).
  Future<Committee> committee(String id) async {
    final row = await _remote.committeeRow(id);
    if (row == null) throw const AppException('NOT_FOUND');
    return Committee.fromJson(row);
  }

  Future<MyMembership?> myMembership(String committeeId) async {
    final row = await _remote.myMemberRow(committeeId);
    return row == null ? null : MyMembership.fromJson(row);
  }

  /// Approved members, manager first, then by name; each with their shares (by label).
  Future<List<Member>> members(String committeeId) async {
    final list = [
      for (final r in await _remote.memberRows(committeeId))
        Member.fromJson(r, shares: [
          for (final s in (r['shares'] as List? ?? const []).cast<Map<String, dynamic>>()) Share.fromJson(s),
        ]..sort((a, b) => compareShareLabels(a.label, b.label))),
    ];
    list.sort((a, b) {
      if (a.role != b.role) return a.role == 'manager' ? -1 : 1;
      return a.displayName.compareTo(b.displayName);
    });
    return list;
  }

  Future<List<RoundLite>> rounds(String committeeId) async =>
      [for (final r in await _remote.roundsFor([committeeId])) RoundLite.fromJson(r)];

  /// Only a manager may call this (the RPC refuses anyone else).
  Future<int> pendingRequestCount(String committeeId) async => (await _remote.pendingRequests(committeeId)).length;
}
