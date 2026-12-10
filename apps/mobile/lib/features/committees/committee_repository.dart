import 'package:supabase_flutter/supabase_flutter.dart';

import 'committee_models.dart';

/// The raw queries behind the repository; faked in tests.
abstract class CommitteeRemote {
  /// My own committee_members rows (pending/approved) with the committee embedded.
  Future<List<Map<String, dynamic>>> myMemberRows();
  Future<List<Map<String, dynamic>>> sharesFor(List<String> committeeIds);
  Future<List<Map<String, dynamic>>> roundsFor(List<String> committeeIds);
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
              .select('committee_id, number, scheduled_date, status, pot')
              .inFilter('committee_id', ids)) as List)
      .cast<Map<String, dynamic>>();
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
}
