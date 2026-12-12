import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row(String status, {String id = 'm1', String cid = 'c1', String role = 'member', bool archived = false}) => {
      'id': id,
      'committee_id': cid,
      'role': role,
      'status': status,
      'committees': {'id': cid, 'name': 'কমিটি $cid', 'status': 'running', 'is_blocked': false, 'archived_by_manager': archived},
    };

class FakeRemote extends Fake implements CommitteeRemote {
  FakeRemote(this.rows);
  final List<Map<String, dynamic>> rows;
  int memberCalls = 0, shareCalls = 0, roundCalls = 0;
  List<String>? shareIds;

  @override
  Future<String> createCommittee(Map<String, dynamic> params) async => throw UnimplementedError();
  @override
  Future<List<Map<String, dynamic>>> previewJoinCode(String code) async => throw UnimplementedError();
  @override
  Future<void> requestJoin(String code) async => throw UnimplementedError();

  @override
  Future<List<Map<String, dynamic>>> myMemberRows() async {
    memberCalls++;
    return rows;
  }

  @override
  Future<List<Map<String, dynamic>>> sharesFor(List<String> ids) async {
    shareCalls++;
    shareIds = ids;
    return [
      {'id': 's1', 'committee_id': 'c1', 'member_id': 'm1'},
      {'id': 's2', 'committee_id': 'c1', 'member_id': 'm1'},
      {'id': 's3', 'committee_id': 'c1', 'member_id': 'other'},
      {'id': 's4', 'committee_id': 'c2', 'member_id': 'x'},
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> roundsFor(List<String> ids) async {
    roundCalls++;
    return [
      for (var i = 1; i <= 12; i++)
        {'committee_id': 'c1', 'number': i, 'scheduled_date': '2027-${(i).toString().padLeft(2, '0')}-10', 'status': i <= 4 ? 'drawn' : 'upcoming', 'pot': 60000 + i},
    ];
  }
}

void main() {
  test('pending card carries no numbers', () {
    final c = CommitteeCard.fromRow(row('pending'));
    expect(c.myStatus, MemberStatus.pending);
    expect(c.name, 'কমিটি c1');
    expect(c.totalShares, isNull);
    expect(c.drawnRounds, isNull);
    expect(c.nextDrawDate, isNull);
    expect(c.nextPot, isNull);
  });

  test('running card computes progress and next draw', () {
    final c = CommitteeCard.fromRow({
      ...row('approved', role: 'manager'),
      'shares': [
        {'id': 's1', 'member_id': 'm1'},
        {'id': 's2', 'member_id': 'm1'},
        {'id': 's3', 'member_id': 'o'},
      ],
      'rounds': [
        for (var i = 12; i >= 1; i--)
          {'number': i, 'scheduled_date': '2027-${i.toString().padLeft(2, '0')}-10', 'status': i <= 4 ? 'drawn' : 'upcoming', 'pot': 1000 * i},
      ],
    });
    expect(c.isManager, isTrue);
    expect(c.totalShares, 3);
    expect(c.myShares, 2);
    expect(c.drawnRounds, 4);
    expect(c.totalRounds, 12);
    expect(c.nextDrawDate, DateTime(2027, 5, 10));
    expect(c.nextPot, 5000);
  });

  test('repository: rejected hidden, own archived hidden, 3 round-trips, per-committee numbers', () async {
    final remote = FakeRemote([
      row('approved'),
      row('rejected', id: 'm9', cid: 'c9'),
      row('approved', id: 'm3', cid: 'c3', role: 'manager', archived: true),
      row('approved', id: 'm4', cid: 'c4', role: 'member', archived: true), // flag is manager-only
      row('pending', id: 'm2', cid: 'c2'),
    ]);
    final cards = await CommitteeRepository(remote).myCommittees();
    expect(cards.map((c) => c.committeeId), ['c1', 'c4', 'c2']);
    expect(remote.memberCalls + remote.shareCalls + remote.roundCalls, 3);
    expect(remote.shareIds, ['c1', 'c4']); // pending is not queried
    final c1 = cards.first;
    expect(c1.totalShares, 3);
    expect(c1.myShares, 2);
    expect(c1.drawnRounds, 4);
    expect(c1.totalRounds, 12);
    expect(cards.last.totalShares, isNull);
  });

  test('no approved committee means no share/round queries', () async {
    final remote = FakeRemote([row('pending')]);
    await CommitteeRepository(remote).myCommittees();
    expect(remote.shareCalls + remote.roundCalls, 0);
  });

  test('RoundLite reads every draw column', () {
    final r = RoundLite.fromJson({
      'id': 'r1',
      'number': 3,
      'scheduled_date': '2027-03-10',
      'status': 'drawn',
      'pot': 60000,
      'winner_share_id': 's1',
      'winner_member_id': 'm1',
      'drawn_at': '2027-03-10T10:30:00+00:00',
      'eligible_share_ids': ['s1', 's2'],
      'cancel_count': 2,
      'payout_given_at': '2027-03-11T08:00:00Z',
      'payout_method': 'cash',
    });
    expect(r.id, 'r1');
    expect(r.winnerMemberId, 'm1');
    expect(r.drawnAt, DateTime.utc(2027, 3, 10, 10, 30));
    expect(r.drawnAt!.isUtc, isTrue);
    expect(r.eligibleShareIds, ['s1', 's2']);
    expect(r.cancelCount, 2);
    expect(r.payoutMethod, 'cash');
    expect(r.isDrawn, isTrue);
    expect(r.isPaidOut, isTrue);
  });

  test('RoundLite defaults when draw columns are missing', () {
    final r = RoundLite.fromJson({'id': 'r1', 'number': 1, 'eligible_share_ids': null});
    expect(r.eligibleShareIds, isEmpty);
    expect(r.cancelCount, 0);
    expect(r.drawnAt, isNull);
    expect(r.isPaidOut, isFalse);
    expect(r.isDrawn, isFalse);
  });

  test('RoundLite reads a Realtime newRecord (full row, timestamps and dates as strings)', () {
    // Shape of `PostgresChangePayload.newRecord` for an UPDATE on rounds.
    final record = <String, dynamic>{
      'id': 'r1',
      'committee_id': 'c1',
      'number': 3,
      'scheduled_date': '2027-03-10',
      'status': 'drawn',
      'pot': 60000,
      'winner_share_id': 's1',
      'winner_member_id': 'm1',
      'drawn_at': '2027-03-10T10:30:05.123456+00:00',
      'drawn_by': 'u1',
      'eligible_share_ids': <dynamic>['s1', 's2'],
      'cancel_count': 1,
      'payout_given_at': '2027-03-11',
      'payout_method': 'bkash',
      'created_at': '2026-12-01T00:00:00+00:00',
    };
    final r = RoundLite.fromJson(record);
    expect(r.scheduledDate, DateTime(2027, 3, 10));
    expect(r.drawnAt, DateTime.utc(2027, 3, 10, 10, 30, 5, 123, 456));
    expect(r.eligibleShareIds, ['s1', 's2']);
    expect(r.payoutGivenAt!.toLocal(), DateTime(2027, 3, 11));
    expect(r.winnerShareId, 's1');

    // Postgres text form, and the row a cancel leaves behind.
    expect(RoundLite.fromJson({...record, 'drawn_at': '2027-03-10 10:30:05+00'}).drawnAt,
        DateTime.utc(2027, 3, 10, 10, 30, 5));
    final cancelled = RoundLite.fromJson({
      ...record,
      'status': 'upcoming',
      'winner_share_id': null,
      'winner_member_id': null,
      'drawn_at': null,
      'eligible_share_ids': null,
      'payout_given_at': null,
      'payout_method': null,
    });
    expect(cancelled.isDrawn, isFalse);
    expect(cancelled.eligibleShareIds, isEmpty);
    expect(cancelled.drawnAt, isNull);
    expect(cancelled.cancelCount, 1);
  });
}
