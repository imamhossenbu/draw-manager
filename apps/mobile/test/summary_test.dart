import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Committee committee({CommitteeStatus status = CommitteeStatus.setup, int installment = 5000}) => Committee(
      id: 'c1',
      name: 'মাসিক ৫০০০',
      installment: installment,
      cadence: Cadence.monthlyDay,
      cadenceValue: 10,
      firstDrawDate: DateTime(2027, 1, 10),
      unpaidRule: UnpaidRule.exclude,
      joinCode: 'DRW-4K7P',
      status: status,
      isBlocked: false,
      managerId: 'u-mgr',
    );

Member member(String id, String userId, String name, List<String> labels, {String role = 'member'}) => Member(
      id: id,
      userId: userId,
      displayName: name,
      role: role,
      status: MemberStatus.approved,
      shares: [for (var i = 0; i < labels.length; i++) Share(id: '$id-$i', memberId: id, label: labels[i])],
    );

RoundLite round(int n, String status, {int? pot, String? winner}) => RoundLite(
      id: 'r$n',
      number: n,
      scheduledDate: DateTime(2027, n, 10),
      status: status,
      pot: pot,
      winnerShareId: winner,
    );

// 12 shares over 4 members.
final members = [
  member('m1', 'u-mgr', 'করিম', ['করিম-১', 'করিম-২', 'করিম-৩'], role: 'manager'),
  member('m2', 'u-2', 'রহিম', ['রহিম-১', 'রহিম-২', 'রহিম-৩', 'রহিম-৪']),
  member('m3', 'u-3', 'সালমা', ['সালমা-১', 'সালমা-২', 'সালমা-৩', 'সালমা-৪']),
  member('m4', 'u-4', 'অ্যাপ নেই', ['x-১']),
];

class Remote extends Fake implements CommitteeRemote {
  Remote({this.members = const [], this.pending = const []});
  final List<Map<String, dynamic>> members;
  final List<Map<String, dynamic>> pending;
  Map<String, dynamic>? committeeRowResult;

  @override
  Future<Map<String, dynamic>?> committeeRow(String id) async => committeeRowResult;
  @override
  Future<List<Map<String, dynamic>>> memberRows(String committeeId) async => members;
  @override
  Future<List<Map<String, dynamic>>> pendingRequests(String committeeId) async => pending;
}

void main() {
  test('setup committee: pot is installment × shares, no next round', () {
    final d = SummaryData.from(committee(), members, const [], 'u-2');
    expect(d.installment, 5000);
    expect(d.pot, 60000); // ৫০০০ × ১২
    expect(d.potEstimated, isTrue);
    expect(d.nextRound, isNull);
    expect(d.nextDate, DateTime(2027, 1, 10)); // falls back to the first draw date
    expect(d.drawnCount, 0);
    expect(d.totalRounds, 0);
  });

  test('running: next round is the lowest-numbered upcoming', () {
    final rounds = [
      round(3, 'upcoming', pot: 60000),
      round(1, 'drawn', pot: 60000, winner: 'm2-0'),
      round(2, 'upcoming', pot: 55000),
    ];
    final d = SummaryData.from(committee(status: CommitteeStatus.running), members, rounds, 'u-2');
    expect(d.nextRound!.number, 2);
    expect(d.pot, 55000);
    expect(d.potEstimated, isFalse);
    expect(d.nextDate, DateTime(2027, 2, 10));
    expect(d.drawnCount, 1);
    expect(d.totalRounds, 3);
  });

  test('recent winners: latest drawn first, at most three, named by share label', () {
    final rounds = [
      round(1, 'drawn', winner: 'm1-0'),
      round(2, 'drawn', winner: 'm2-1'),
      round(3, 'drawn', winner: 'm3-0'),
      round(4, 'drawn', winner: 'm2-2'),
      round(5, 'upcoming'),
    ];
    final d = SummaryData.from(committee(status: CommitteeStatus.running), members, rounds, 'u-2');
    expect(d.recentWinners.map((w) => (w.number, w.label)), [(4, 'রহিম-৩'), (3, 'সালমা-১'), (2, 'রহিম-২')]);
  });

  test('my shares listed first, with labels', () {
    final d = SummaryData.from(committee(), members, const [], 'u-2');
    expect(d.myShares.map((s) => s.label), ['রহিম-১', 'রহিম-২', 'রহিম-৩', 'রহিম-৪']);
    expect(SummaryData.from(committee(), members, const [], 'nobody').myShares, isEmpty);
  });

  group('repository', () {
    Map<String, dynamic> row(String id, String name, String role, [List<Map<String, dynamic>> shares = const []]) => {
          'id': id,
          'user_id': 'u-$id',
          'display_name': name,
          'role': role,
          'status': 'approved',
          'shares': shares,
        };

    test('members: manager first, then by name; shares attached', () async {
      final repo = CommitteeRepository(Remote(members: [
        row('b', 'সালমা', 'member', [
          {'id': 's2', 'member_id': 'b', 'label': 'সালমা'},
        ]),
        row('a', 'রহিম', 'member'),
        row('m', 'জসিম', 'manager'),
      ]));
      final list = await repo.members('c1');
      expect(list.map((m) => m.id), ['m', 'a', 'b']);
      expect(list.last.shares.single.label, 'সালমা');
    });

    test('committee: missing row throws NOT_FOUND', () async {
      final repo = CommitteeRepository(Remote());
      expect(repo.committee('c1'), throwsA(isA<Exception>()));
    });

    test('pendingRequestCount counts the rows', () async {
      final repo = CommitteeRepository(Remote(pending: [
        {'member_id': 'x'},
        {'member_id': 'y'},
      ]));
      expect(await repo.pendingRequestCount('c1'), 2);
    });
  });
}
