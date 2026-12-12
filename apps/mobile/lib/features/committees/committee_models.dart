enum Cadence {
  everyNDays('every_n_days'),
  monthlyDay('monthly_day');

  const Cadence(this.wire);
  final String wire;
  static Cadence parse(String? s) => values.firstWhere((e) => e.wire == s, orElse: () => Cadence.monthlyDay);
}

enum UnpaidRule {
  exclude,
  warn;

  static UnpaidRule parse(String? s) => values.firstWhere((e) => e.name == s, orElse: () => UnpaidRule.exclude);
}

/// How instalments are paid: one per draw, or one per day ([Committee.drawAmount] is then the pot).
enum KistiMode {
  perDraw('per_draw'),
  daily('daily');

  const KistiMode(this.wire);
  final String wire;
  static KistiMode parse(String? s) => values.firstWhere((e) => e.wire == s, orElse: () => KistiMode.perDraw);
}

enum CommitteeStatus {
  setup,
  running,
  finished;

  static CommitteeStatus parse(String? s) => values.firstWhere((e) => e.name == s, orElse: () => CommitteeStatus.setup);
}

enum MemberStatus {
  pending,
  approved,
  rejected,
  removed;

  static MemberStatus parse(String? s) => values.firstWhere((e) => e.name == s, orElse: () => MemberStatus.pending);
}

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse(v as String);

/// One row of the home list: my membership plus the committee it is in.
/// Pending cards carry only name and state (no numbers: RLS hides shares/rounds from them).
class CommitteeCard {
  const CommitteeCard({
    required this.committeeId,
    required this.name,
    required this.myRole,
    required this.myStatus,
    required this.committeeStatus,
    required this.isBlocked,
    this.totalShares,
    this.myShares,
    this.drawnRounds,
    this.totalRounds,
    this.nextDrawDate,
    this.nextPot,
  });

  final String committeeId;
  final String name;
  final String myRole; // manager | member
  final MemberStatus myStatus;
  final CommitteeStatus committeeStatus;
  final bool isBlocked;
  final int? totalShares;
  final int? myShares;
  final int? drawnRounds;
  final int? totalRounds;
  final DateTime? nextDrawDate;
  final int? nextPot;

  bool get isManager => myRole == 'manager';

  /// [row] is a committee_members row with an embedded `committees` map. The optional
  /// `shares` ([{id, member_id}]) and `rounds` ([{number, scheduled_date, status, pot}])
  /// lists are merged in by the repository for approved memberships.
  factory CommitteeCard.fromRow(Map<String, dynamic> row) {
    final c = row['committees'] as Map<String, dynamic>;
    final status = MemberStatus.parse(row['status'] as String?);
    final shares = (row['shares'] as List?)?.cast<Map<String, dynamic>>();
    final rounds = (row['rounds'] as List?)?.cast<Map<String, dynamic>>();

    DateTime? nextDate;
    int? nextPot;
    int? drawn;
    if (rounds != null) {
      drawn = rounds.where((r) => r['status'] == 'drawn').length;
      final upcoming = rounds.where((r) => r['status'] != 'drawn').toList()
        ..sort((a, b) => (a['number'] as num).compareTo(b['number'] as num));
      if (upcoming.isNotEmpty) {
        nextDate = _date(upcoming.first['scheduled_date']);
        nextPot = (upcoming.first['pot'] as num?)?.toInt();
      }
    }
    return CommitteeCard(
      committeeId: c['id'] as String,
      name: c['name'] as String,
      myRole: row['role'] as String? ?? 'member',
      myStatus: status,
      committeeStatus: CommitteeStatus.parse(c['status'] as String?),
      isBlocked: c['is_blocked'] as bool? ?? false,
      totalShares: shares?.length,
      myShares: shares?.where((s) => s['member_id'] == row['id']).length,
      drawnRounds: drawn,
      totalRounds: rounds?.length,
      nextDrawDate: nextDate,
      nextPot: nextPot,
    );
  }
}

class Committee {
  const Committee({
    required this.id,
    required this.name,
    required this.installment,
    required this.cadence,
    required this.cadenceValue,
    required this.firstDrawDate,
    required this.unpaidRule,
    required this.joinCode,
    required this.status,
    required this.isBlocked,
    required this.managerId,
    this.startedAt,
    this.kistiMode = KistiMode.perDraw,
    this.drawAmount,
  });

  final String id;
  final String name;
  final int installment;
  final Cadence cadence;
  final int cadenceValue;
  final DateTime? firstDrawDate;
  final UnpaidRule unpaidRule;
  final String? joinCode;
  final CommitteeStatus status;
  final bool isBlocked;
  final String managerId;
  final DateTime? startedAt;
  final KistiMode kistiMode;

  /// Daily committees only: what each draw pays out at first.
  final int? drawAmount;

  bool get isDaily => kistiMode == KistiMode.daily;

  static const columns = 'id, name, installment, cadence, cadence_value, first_draw_date, unpaid_rule, '
      'join_code, status, is_blocked, manager_id, started_at, kisti_mode, draw_amount';

  factory Committee.fromJson(Map<String, dynamic> j) => Committee(
        id: j['id'] as String,
        name: j['name'] as String,
        installment: (j['installment'] as num).toInt(),
        cadence: Cadence.parse(j['cadence'] as String?),
        cadenceValue: (j['cadence_value'] as num?)?.toInt() ?? 0,
        firstDrawDate: _date(j['first_draw_date']),
        unpaidRule: UnpaidRule.parse(j['unpaid_rule'] as String?),
        joinCode: j['join_code'] as String?,
        status: CommitteeStatus.parse(j['status'] as String?),
        isBlocked: j['is_blocked'] as bool? ?? false,
        managerId: j['manager_id'] as String,
        startedAt: _date(j['started_at']),
        kistiMode: KistiMode.parse(j['kisti_mode'] as String?),
        drawAmount: (j['draw_amount'] as num?)?.toInt(),
      );
}

class Share {
  const Share({required this.id, required this.memberId, required this.label});
  final String id;
  final String memberId;
  final String label;

  factory Share.fromJson(Map<String, dynamic> j) =>
      Share(id: j['id'] as String, memberId: j['member_id'] as String, label: j['label'] as String? ?? '');
}

class Member {
  const Member({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.role,
    required this.status,
    this.requestedAt,
    this.approvedAt,
    this.shares = const [],
    this.avatarUrl,
  });

  final String id;
  final String? userId;
  final String displayName;

  /// The app user's profile photo (from `member_profiles`), or null.
  final String? avatarUrl;
  final String role;
  final MemberStatus status;
  final DateTime? requestedAt;
  final DateTime? approvedAt;
  final List<Share> shares;

  bool get hasApp => userId != null;

  /// Never `select *`: the phone column is not granted.
  static const columns = 'id, committee_id, user_id, display_name, role, status, requested_at, approved_at';

  factory Member.fromJson(Map<String, dynamic> j, {List<Share> shares = const [], String? avatarUrl}) => Member(
        id: j['id'] as String,
        userId: j['user_id'] as String?,
        displayName: j['display_name'] as String? ?? '',
        role: j['role'] as String? ?? 'member',
        status: MemberStatus.parse(j['status'] as String?),
        requestedAt: _date(j['requested_at']),
        approvedAt: _date(j['approved_at']),
        shares: shares,
        avatarUrl: avatarUrl,
      );
}

/// My own committee_members row in one committee (the pending state has no tabs).
class MyMembership {
  const MyMembership({required this.id, required this.role, required this.status});
  final String id;
  final String role;
  final MemberStatus status;

  bool get isManager => role == 'manager';
  bool get isApproved => status == MemberStatus.approved;

  factory MyMembership.fromJson(Map<String, dynamic> j) => MyMembership(
        id: j['id'] as String,
        role: j['role'] as String? ?? 'member',
        status: MemberStatus.parse(j['status'] as String?),
      );
}

/// The few round columns the summary needs; [status] is the raw `round_status` ('upcoming', 'drawn', ...).
class RoundLite {
  const RoundLite({
    required this.id,
    required this.number,
    required this.scheduledDate,
    required this.status,
    this.pot,
    this.winnerShareId,
    this.winnerMemberId,
    this.drawnAt,
    this.eligibleShareIds = const [],
    this.cancelCount = 0,
    this.payoutGivenAt,
    this.payoutMethod,
  });

  final String id;
  final int number;
  final DateTime? scheduledDate;
  final String status;
  final int? pot;
  final String? winnerShareId;
  final String? winnerMemberId;
  final DateTime? drawnAt;
  final List<String> eligibleShareIds;
  final int cancelCount;
  final DateTime? payoutGivenAt;
  final String? payoutMethod;

  bool get isDrawn => status == 'drawn';
  bool get isPaidOut => payoutGivenAt != null;

  static const columns = 'id, number, scheduled_date, status, pot, winner_share_id, winner_member_id, '
      'drawn_at, eligible_share_ids, cancel_count, payout_given_at, payout_method';

  factory RoundLite.fromJson(Map<String, dynamic> j) => RoundLite(
        id: j['id'] as String,
        number: (j['number'] as num).toInt(),
        scheduledDate: _date(j['scheduled_date']),
        status: j['status'] as String? ?? 'upcoming',
        pot: (j['pot'] as num?)?.toInt(),
        winnerShareId: j['winner_share_id'] as String?,
        winnerMemberId: j['winner_member_id'] as String?,
        drawnAt: _date(j['drawn_at'])?.toUtc(),
        eligibleShareIds: [for (final e in (j['eligible_share_ids'] as List?) ?? const []) e as String],
        cancelCount: (j['cancel_count'] as num?)?.toInt() ?? 0,
        payoutGivenAt: _date(j['payout_given_at'])?.toUtc(),
        payoutMethod: j['payout_method'] as String?,
      );
}

class RecentWinner {
  const RecentWinner({required this.number, required this.label});
  final int number;
  final String label;
}

/// Everything the summary tab shows, worked out from the three server reads.
class SummaryData {
  const SummaryData({
    required this.installment,
    required this.pot,
    required this.potEstimated,
    required this.nextRound,
    required this.nextDate,
    required this.drawnCount,
    required this.totalRounds,
    required this.myShares,
    required this.recentWinners,
  });

  final int installment;

  /// What the next draw pays out. Before the committee starts it is installment x total shares
  /// (daily: the draw amount).
  final int pot;
  final bool potEstimated;
  final RoundLite? nextRound;

  /// The next round's date; before the committee starts, the planned first draw date.
  final DateTime? nextDate;
  final int drawnCount;
  final int totalRounds;
  final List<Share> myShares;

  /// Latest drawn rounds first, at most three. Shown from step 2.
  final List<RecentWinner> recentWinners;

  factory SummaryData.from(Committee c, List<Member> members, List<RoundLite> rounds, String myUserId) {
    final allShares = [for (final m in members) ...m.shares];
    final upcoming = rounds.where((r) => !r.isDrawn).toList()..sort((a, b) => a.number.compareTo(b.number));
    final next = upcoming.isEmpty ? null : upcoming.first;
    final setup = c.status == CommitteeStatus.setup;
    final labels = {for (final s in allShares) s.id: s.label};
    final drawn = rounds.where((r) => r.isDrawn && r.winnerShareId != null).toList()
      ..sort((a, b) => b.number.compareTo(a.number));
    return SummaryData(
      installment: c.installment,
      // Daily: each draw pays the committee's draw amount until a manager changes a round's pot.
      pot: next?.pot ?? (c.isDaily ? c.drawAmount ?? 0 : c.installment * allShares.length),
      potEstimated: c.isDaily ? next?.pot == null && c.drawAmount == null : setup || next?.pot == null,
      nextRound: next,
      nextDate: next?.scheduledDate ?? (setup ? c.firstDrawDate : null),
      drawnCount: rounds.where((r) => r.isDrawn).length,
      totalRounds: rounds.length,
      myShares: [for (final m in members) if (m.userId == myUserId) ...m.shares],
      recentWinners: [
        for (final r in drawn.take(3)) RecentWinner(number: r.number, label: labels[r.winnerShareId] ?? ''),
      ],
    );
  }
}

/// A row of `pending_join_requests`.
class JoinRequest {
  const JoinRequest({
    required this.memberId,
    required this.userId,
    required this.displayName,
    required this.phone,
    required this.requestedAt,
    this.offlineMatchId,
    this.offlineMatchName,
  });

  final String memberId;
  final String userId;
  final String displayName;
  final String phone;
  final DateTime? requestedAt;
  final String? offlineMatchId;
  final String? offlineMatchName;

  factory JoinRequest.fromJson(Map<String, dynamic> j) => JoinRequest(
        memberId: j['member_id'] as String,
        userId: j['user_id'] as String,
        displayName: j['display_name'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        requestedAt: _date(j['requested_at']),
        offlineMatchId: j['offline_match_id'] as String?,
        offlineMatchName: j['offline_match_name'] as String?,
      );
}

/// Result of `preview_join_code`: what a code points at, before asking to join.
class JoinPreview {
  const JoinPreview({
    required this.committeeId,
    required this.name,
    required this.managerName,
    required this.installment,
    required this.status,
    this.kistiMode = KistiMode.perDraw,
    this.drawAmount,
  });

  /// [row] is the single row the RPC returns.
  factory JoinPreview.fromRow(Map<String, dynamic> row) => JoinPreview(
        committeeId: row['committee_id'] as String,
        name: row['name'] as String,
        managerName: (row['manager_name'] as String?) ?? '',
        installment: (row['installment'] as num).toInt(),
        status: CommitteeStatus.parse(row['status'] as String?),
        kistiMode: KistiMode.parse(row['kisti_mode'] as String?),
        drawAmount: (row['draw_amount'] as num?)?.toInt(),
      );

  final String committeeId;
  final String name;
  final String managerName;

  /// Per name per draw; per name per day when [isDaily].
  final int installment;
  final CommitteeStatus status;
  final KistiMode kistiMode;

  /// Daily only: what each draw's winner gets.
  final int? drawAmount;

  bool get isDaily => kistiMode == KistiMode.daily;
}

const _bnDigitsLatin = '০১২৩৪৫৬৭৮৯';

String _toLatin(String s) => s.split('').map((c) {
      final i = _bnDigitsLatin.indexOf(c);
      return i >= 0 ? '$i' : c;
    }).join();

/// "drw-4k7p ", "DRW4K7P", "4k7p", " drw 4k7p" -> "DRW-4K7P". Empty input -> "".
String normalizeJoinCode(String input) {
  var s = _toLatin(input).toUpperCase().replaceAll(RegExp(r'[\s\-_]'), '');
  if (s.isEmpty) return '';
  // Codes are DRW- plus 4 characters; only strip a prefix when something longer follows,
  // so a bare body that happens to start with DRW is kept.
  if (s.startsWith('DRW') && s.length > 4) s = s.substring(3);
  return 'DRW-$s';
}

/// A whole-number field typed in Latin or Bangla digits; null when not purely digits.
int? parseIntInput(String text) {
  final s = _toLatin(text.trim());
  if (!RegExp(r'^[0-9]{1,9}$').hasMatch(s)) return null;
  return int.parse(s);
}

const maxEveryNDays = 365;

/// Returns a translation key for the first problem, or null when the form can be sent.
/// [today] is injectable for tests; the first draw may be today or later.
String? validateCreateForm({
  required String name,
  required String installmentText,
  required Cadence cadence,
  required String cadenceValueText,
  required DateTime? firstDraw,
  DateTime? today,
  KistiMode kistiMode = KistiMode.perDraw,
  String drawAmountText = '',
}) {
  if (name.trim().isEmpty) return 'create.errors.name';
  final inst = parseIntInput(installmentText);
  if (inst == null || inst <= 0) return 'create.errors.installment';
  final v = parseIntInput(cadenceValueText);
  final okValue = v != null &&
      (cadence == Cadence.monthlyDay ? (v >= 1 && v <= 31) : (v >= 1 && v <= maxEveryNDays));
  if (!okValue) return 'create.errors.cadence';
  final t = today ?? DateTime.now();
  final todayOnly = DateTime(t.year, t.month, t.day);
  if (firstDraw == null || DateTime(firstDraw.year, firstDraw.month, firstDraw.day).isBefore(todayOnly)) {
    return 'create.errors.firstDraw';
  }
  if (kistiMode == KistiMode.daily) {
    final amount = parseIntInput(drawAmountText);
    if (amount == null || amount <= 0) return 'create.errors.drawAmount';
  }
  return null;
}

/// Days to reach [drawAmount] when [names] names each pay [daily] a day (rounded up); null when it can't be worked out.
int? dailyTargetDays(int? daily, int? drawAmount, int names) {
  if (daily == null || drawAmount == null || daily <= 0 || drawAmount <= 0 || names <= 0) return null;
  final perDay = daily * names;
  return (drawAmount + perDay - 1) ~/ perDay;
}
