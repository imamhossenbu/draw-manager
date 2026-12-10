import 'package:draw_manager/features/kisti/kisti_models.dart';
import 'package:draw_manager/features/kisti/kisti_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class CapRemote extends Fake implements KistiRemote {
  final calls = <(String, Map<String, dynamic>)>[];
  dynamic rpcResult;
  List<Map<String, dynamic>> status = [];
  List<Map<String, dynamic>> pub = [];
  List<Map<String, dynamic>> priv = [];

  @override
  Future<List<Map<String, dynamic>>> roundStatus(String roundId) async => status;
  @override
  Future<List<Map<String, dynamic>>> publicPayments(String roundId) async => pub;
  @override
  Future<List<Map<String, dynamic>>> privatePayments(String roundId) async => priv;
  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    return rpcResult;
  }
}

Map<String, dynamic> _s(String id, String label, String member, bool paid) =>
    {'share_id': id, 'label': label, 'member_id': member, 'paid': paid};

void main() {
  final day = DateTime(2027, 1, 5);

  test('roundKisti joins status, public and private rows', () async {
    final r = CapRemote()
      ..status = [_s('s1', 'রহিম-১', 'm1', false), _s('s2', 'করিম-১', 'm2', true), _s('s3', 'সালমা-১', 'm3', true)]
      ..pub = [
        {'id': 'p2', 'share_id': 's2', 'paid_on': '2027-01-03', 'method': 'bkash'},
        {'id': 'p3', 'share_id': 's3', 'paid_on': '2027-01-04', 'method': 'cash'},
      ]
      ..priv = [
        {'id': 'p3', 'share_id': 's3', 'txn_id': 'T9', 'note': 'ok'},
      ];
    final l = await KistiRepository(r).roundKisti('r1');
    final byId = {for (final k in l) k.shareId: k};
    expect(byId['s1']!.payment, isNull);
    expect(byId['s2']!.payment!.method, PayMethod.bkash);
    expect(byId['s2']!.payment!.paidOn, DateTime(2027, 1, 3));
    expect(byId['s2']!.payment!.txnId, isNull);
    expect(byId['s3']!.payment!.txnId, 'T9');
    expect(byId['s3']!.payment!.note, 'ok');
  });

  test('my shares first, then by numeric label', () async {
    final r = CapRemote()
      ..status = [
        _s('a', 'করিম-১', 'm2', false),
        _s('b', 'রহিম-১০', 'm1', false),
        _s('c', 'রহিম-২', 'm1', false),
      ];
    final l = await KistiRepository(r).roundKisti('r1', myMemberId: 'm1');
    expect(l.map((k) => k.label), ['রহিম-২', 'রহিম-১০', 'করিম-১']);
  });

  test('recordPayment sends the exact params, blank txn becomes null', () async {
    final r = CapRemote()..rpcResult = 'pay1';
    final id = await KistiRepository(r)
        .recordPayment(roundId: 'r1', shareId: 's1', paidOn: day, method: PayMethod.bkash, txn: '  ');
    expect(id, 'pay1');
    expect(r.calls.single.$1, 'record_payment');
    expect(r.calls.single.$2,
        {'p_round': 'r1', 'p_share': 's1', 'p_paid_on': '2027-01-05', 'p_method': 'bkash', 'p_txn': null, 'p_note': null});
  });

  test('recordBulk returns the server count', () async {
    final r = CapRemote()..rpcResult = 2;
    final n = await KistiRepository(r)
        .recordBulk(roundId: 'r1', shareIds: ['s1', 's2', 's3'], paidOn: day, method: PayMethod.cash);
    expect(n, 2);
    expect(r.calls.single.$1, 'record_payments_bulk');
    expect(r.calls.single.$2,
        {'p_round': 'r1', 'p_shares': ['s1', 's2', 's3'], 'p_paid_on': '2027-01-05', 'p_method': 'cash'});
  });

  test('updatePayment and deletePayment call the right rpc', () async {
    final r = CapRemote();
    final repo = KistiRepository(r);
    await repo.updatePayment(paymentId: 'p1', paidOn: day, method: PayMethod.nagad, txn: 'X1', note: ' n ');
    await repo.deletePayment('p1');
    expect(r.calls[0].$1, 'update_payment');
    expect(r.calls[0].$2,
        {'p_payment': 'p1', 'p_paid_on': '2027-01-05', 'p_method': 'nagad', 'p_txn': 'X1', 'p_note': 'n'});
    expect(r.calls[1].$1, 'delete_payment');
    expect(r.calls[1].$2, {'p_payment': 'p1'});
  });

  test('PayMethod.parse and keys', () {
    expect(PayMethod.parse('nagad'), PayMethod.nagad);
    expect(PayMethod.parse('x'), isNull);
    expect(PayMethod.parse(null), isNull);
    expect(PayMethod.rocket.labelKey, 'kisti.method.rocket');
    expect(PayMethod.bank.wire, 'bank');
  });
}
