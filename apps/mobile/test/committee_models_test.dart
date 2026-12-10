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
}
