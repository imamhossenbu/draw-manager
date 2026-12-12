import 'package:flutter_test/flutter_test.dart';
import 'package:draw_manager/features/draw/draw_models.dart';
import 'package:draw_manager/features/draw/draw_repository.dart';
import 'package:draw_manager/features/kisti/kisti_models.dart';

class FakeDrawRemote implements DrawRemote {
  final calls = <(String, Map<String, dynamic>)>[];
  List<Map<String, dynamic>> previewRows = [];
  List<Map<String, dynamic>> cancelledRows = [];
  Object? rpcResult;
  final updates = Stream<Map<String, dynamic>>.fromIterable([
    roundsJoinedRecord,
    {'id': 'r1', 'number': 2, 'scheduled_date': '2027-01-10', 'status': 'drawn', 'winner_share_id': 's1'},
  ]);

  @override
  Future<List<Map<String, dynamic>>> preview(String roundId) async => previewRows;
  @override
  Future<List<Map<String, dynamic>>> cancelledDraws(String committeeId) async => cancelledRows;
  @override
  Stream<Map<String, dynamic>> roundUpdates(String committeeId) => updates;
  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    return rpcResult;
  }
}

void main() {
  late FakeDrawRemote remote;
  late DrawRepository repo;
  setUp(() {
    remote = FakeDrawRemote();
    repo = DrawRepository(remote);
  });

  test('preview sorts by label', () async {
    remote.previewRows = [
      {'share_id': 'b', 'label': 'Rahim-10', 'eligible': true, 'unpaid': false},
      {'share_id': 'a', 'label': 'Rahim-2', 'eligible': false, 'unpaid': true},
    ];
    final p = await repo.preview('r1');
    expect(p.map((e) => e.shareId), ['a', 'b']);
    expect(p.first.unpaid, isTrue);
    expect(p.first.eligible, isFalse);
  });

  test('drawRound sends param and returns winner', () async {
    remote.rpcResult = 'share-9';
    expect(await repo.drawRound('r1'), 'share-9');
    expect(remote.calls.single.$1, 'draw_round');
    expect(remote.calls.single.$2, {'p_round': 'r1'});
  });

  test('cancelDraw trims reason', () async {
    await repo.cancelDraw('r1', '  wrong  ');
    expect(remote.calls.single.$1, 'cancel_draw');
    expect(remote.calls.single.$2, {'p_round': 'r1', 'p_reason': 'wrong'});
  });

  test('setRoundDate, markPayout, transferShare', () async {
    await repo.setRoundDate('r1', DateTime(2027, 1, 5));
    await repo.markPayout('r1', PayMethod.cash, DateTime(2027, 1, 11));
    await repo.transferShare('s1', 'm2');
    expect(remote.calls[0].$1, 'set_round_date');
    expect(remote.calls[0].$2, {'p_round': 'r1', 'p_date': '2027-01-05'});
    expect(remote.calls[1].$1, 'mark_payout');
    expect(remote.calls[1].$2, {'p_round': 'r1', 'p_method': 'cash', 'p_on': '2027-01-11'});
    expect(remote.calls[2].$1, 'transfer_share');
    expect(remote.calls[2].$2, {'p_share': 's1', 'p_to_member': 'm2'});
  });

  test('cancelledDraws maps rows', () async {
    remote.cancelledRows = [
      {
        'round_id': 'r1',
        'winner_share_id': 's1',
        'drawn_at': '2027-01-10T05:00:00Z',
        'cancelled_at': '2027-01-10T06:00:00Z',
        'reason': 'oops',
        'eligible_share_ids': ['s1', 's2'],
      },
    ];
    final c = (await repo.cancelledDraws('c1')).single;
    expect(c.roundId, 'r1');
    expect(c.reason, 'oops');
    expect(c.eligibleShareIds, ['s1', 's2']);
    expect(c.cancelledAt.isUtc, isTrue);
  });

  test('roundUpdates reports the channel joining, then maps rows to RoundLite', () async {
    final events = await repo.roundUpdates('c1').toList();
    expect(events.first, isA<RoundsJoined>());
    final r = (events.last as RoundChanged).round;
    expect(r.number, 2);
    expect(r.isDrawn, isTrue);
    expect(r.winnerShareId, 's1');
  });
}
