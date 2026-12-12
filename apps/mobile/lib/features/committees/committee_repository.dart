import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors.dart';
import '../../core/phone.dart';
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

  /// `member_profiles` rows (`id`, `avatar_url`) for these app users.
  Future<List<Map<String, dynamic>>> avatarRows(List<String> userIds);

  /// `pending_join_requests` (manager only); the rows.
  Future<List<Map<String, dynamic>>> pendingRequests(String committeeId);

  /// Any other RPC, by its name and parameters; returns whatever it returns.
  Future<dynamic> rpc(String fn, Map<String, dynamic> params);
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
  Future<List<Map<String, dynamic>>> avatarRows(List<String> userIds) async =>
      ((await _c.from('member_profiles').select('id, avatar_url').inFilter('id', userIds)) as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<List<Map<String, dynamic>>> pendingRequests(String committeeId) async =>
      ((await _c.rpc('pending_join_requests', params: {'p_committee': committeeId})) as List)
          .cast<Map<String, dynamic>>();

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) => _c.rpc(fn, params: params);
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
    KistiMode kistiMode = KistiMode.perDraw,
    int? drawAmount,
  }) =>
      _remote.createCommittee({
        'p_name': name.trim(),
        'p_installment': installment,
        'p_cadence': cadence.wire,
        'p_cadence_value': cadenceValue,
        'p_first_draw': _ymd(firstDraw),
        'p_unpaid_rule': unpaidRule.name,
        // per_draw keeps the old call; the server defaults to it.
        if (kistiMode == KistiMode.daily) ...{'p_kisti_mode': kistiMode.wire, 'p_draw_amount': drawAmount},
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
  /// Photos come from one extra read and are best effort: without them the initials show.
  Future<List<Member>> members(String committeeId) async {
    final rows = await _remote.memberRows(committeeId);
    final avatars = await _avatars([for (final r in rows) ?r['user_id'] as String?]);
    final list = [
      for (final r in rows)
        Member.fromJson(r, avatarUrl: avatars[r['user_id']], shares: [
          for (final s in (r['shares'] as List? ?? const []).cast<Map<String, dynamic>>()) Share.fromJson(s),
        ]..sort((a, b) => compareShareLabels(a.label, b.label))),
    ];
    list.sort((a, b) {
      if (a.role != b.role) return a.role == 'manager' ? -1 : 1;
      return a.displayName.compareTo(b.displayName);
    });
    return list;
  }

  Future<Map<String, String>> _avatars(List<String> userIds) async {
    if (userIds.isEmpty) return const {};
    try {
      return {
        for (final r in await _remote.avatarRows(userIds))
          if (r['avatar_url'] is String && (r['avatar_url'] as String).isNotEmpty) r['id'] as String: r['avatar_url'] as String,
      };
    } catch (_) {
      return const {};
    }
  }

  Future<List<RoundLite>> rounds(String committeeId) async =>
      [for (final r in await _remote.roundsFor([committeeId])) RoundLite.fromJson(r)];

  /// Only a manager may call this (the RPC refuses anyone else).
  Future<int> pendingRequestCount(String committeeId) async => (await _remote.pendingRequests(committeeId)).length;

  // ---- Manager tools: one RPC each; the server enforces every rule. ----

  Future<List<JoinRequest>> pendingJoinRequests(String committeeId) async =>
      [for (final r in await _remote.pendingRequests(committeeId)) JoinRequest.fromJson(r)];

  /// [shares] must be 0 when linking to an offline member or when the committee is running.
  Future<void> respondJoinRequest(String memberId,
      {required bool approve, int shares = 1, String? linkOfflineId}) async {
    await _remote.rpc('respond_join_request', {
      'p_member': memberId,
      'p_approve': approve,
      'p_shares': shares,
      'p_link_offline': linkOfflineId,
    });
  }

  /// A phone that is typed but not a valid Bangladeshi number is refused here, before the server.
  Future<String> addOfflineMember(String committeeId, {required String name, String? phone, int shares = 1}) async {
    String? normalized;
    if (phone != null && phone.trim().isNotEmpty) {
      normalized = normalizePhone(phone);
      if (normalized == null) throw const AppException('INVALID_PHONE');
    }
    return (await _remote.rpc('add_offline_member', {
      'p_committee': committeeId,
      'p_name': name.trim(),
      'p_phone': normalized,
      'p_shares': shares,
    })) as String;
  }

  Future<void> addShares(String memberId, int count) async {
    await _remote.rpc('add_shares', {'p_member': memberId, 'p_count': count});
  }

  Future<void> renameShare(String shareId, String label) async {
    await _remote.rpc('rename_share', {'p_share': shareId, 'p_label': label.trim()});
  }

  Future<void> removeShare(String shareId) async {
    await _remote.rpc('remove_share', {'p_share': shareId});
  }

  Future<void> removeMember(String memberId) async {
    await _remote.rpc('remove_member', {'p_member_id': memberId});
  }

  /// member id -> phone (normalized, may be absent for members without one). Manager only.
  Future<Map<String, String>> memberContacts(String committeeId) async {
    final rows = (await _remote.rpc('committee_member_contacts', {'p_committee_id': committeeId})) as List;
    return {
      for (final r in rows.cast<Map<String, dynamic>>())
        if (r['phone'] != null) r['member_id'] as String: r['phone'] as String,
    };
  }

  Future<String> regenerateJoinCode(String committeeId) async =>
      (await _remote.rpc('regenerate_join_code', {'p_committee': committeeId})) as String;

  Future<void> updateCommittee(String id, {required String name, required UnpaidRule unpaidRule}) async {
    await _remote.rpc('update_committee', {'p_committee': id, 'p_name': name.trim(), 'p_unpaid_rule': unpaidRule.name});
  }

  Future<void> deleteCommittee(String id) async {
    await _remote.rpc('delete_committee', {'p_committee': id});
  }

  /// Returns the number of names (= draws). [firstDraw] replaces the planned first draw date.
  Future<int> startCommittee(String id, {DateTime? firstDraw}) async => ((await _remote.rpc('start_committee', {
        'p_committee': id,
        if (firstDraw != null) 'p_first_draw': _ymd(firstDraw),
      })) as num)
          .toInt();
}
