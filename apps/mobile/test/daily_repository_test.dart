import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/draw/draw_repository.dart';
import 'package:draw_manager/features/kisti/kisti_models.dart';
import 'package:draw_manager/features/kisti/kisti_providers.dart';
import 'package:draw_manager/features/kisti/kisti_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class CapCommitteeRemote extends Fake implements CommitteeRemote {
  Map<String, dynamic>? created;
  final calls = <(String, Map<String, dynamic>)>[];

  @override
  Future<String> createCommittee(Map<String, dynamic> params) async {
    created = params;
    return 'new-id';
  }

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    return 4;
  }
}

class CapKistiRemote extends Fake implements KistiRemote {
  final calls = <(String, Map<String, dynamic>)>[];
  dynamic rpcResult;
  List<Map<String, dynamic>> status = [];
  List<Map<String, dynamic>> pub = [];
  List<Map<String, dynamic>> priv = [];
  List<Map<String, dynamic>> dayRows = [];
  (String, DateTime, DateTime)? askedDays;
  int publicReads = 0;

  /// round_paid_days rows: share_id, paid_days.
  List<Map<String, dynamic>> paidDayRows = [];

  /// Every (which, round, day) the day reads were asked for.
  final dayReads = <(String, String, DateTime)>[];

  @override
  Future<List<Map<String, dynamic>>> roundStatus(String roundId) async => status;
  @override
  Future<List<Map<String, dynamic>>> publicPayments(String roundId) async {
    publicReads++;
    return pub;
  }

  @override
  Future<List<Map<String, dynamic>>> privatePayments(String roundId) async => priv;
  @override
  Future<List<Map<String, dynamic>>> dayPublicPayments(String roundId, DateTime day) async {
    dayReads.add(('public', roundId, day));
    return [
      for (final p in pub)
        if (p['for_date'] == _ymd(day)) p,
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> dayPrivatePayments(String roundId, DateTime day) async {
    dayReads.add(('private', roundId, day));
    final ids = {
      for (final p in pub)
        if (p['for_date'] == _ymd(day)) p['id'],
    };
    return [
      for (final p in priv)
        if (ids.contains(p['id'])) p,
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> paidDays(String roundId) async => paidDayRows;
  @override
  Future<List<Map<String, dynamic>>> shareDayRows(String shareId, DateTime from, DateTime to) async {
    askedDays = (shareId, from, to);
    return dayRows;
  }

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    return rpcResult;
  }
}

class CapDrawRemote extends Fake implements DrawRemote {
  final calls = <(String, Map<String, dynamic>)>[];
  dynamic rpcResult;
  List<Map<String, dynamic>> previewRows = [];

  @override
  Future<List<Map<String, dynamic>>> preview(String roundId) async => previewRows;
  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    return rpcResult;
  }
}

Map<String, dynamic> _committeeRow({Map<String, dynamic> extra = const {}}) => {
  'id': 'c1',
  'name': 'দৈনিক',
  'installment': 100,
  'cadence': 'every_n_days',
  'cadence_value': 10,
  'first_draw_date': '2027-01-10',
  'unpaid_rule': 'warn',
  'join_code': 'DRW-AAAA',
  'status': 'running',
  'is_blocked': false,
  'manager_id': 'u1',
  'started_at': '2026-12-31T19:30:00+00:00', // 2027-01-01 01:30 in Dhaka
  ...extra,
};

/// Records compare their maps by identity, so check the parts.
void expectCall((String, Map<String, dynamic>) call, String fn, Map<String, dynamic> params) {
  expect(call.$1, fn);
  expect(call.$2, params);
}

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

void main() {
  group('Committee', () {
    test('reads kisti_mode and draw_amount', () {
      final c = Committee.fromJson(_committeeRow(extra: {'kisti_mode': 'daily', 'draw_amount': 10000}));
      expect(c.kistiMode, KistiMode.daily);
      expect(c.drawAmount, 10000);
    });

    test('an old row without the columns is per_draw', () {
      final c = Committee.fromJson(_committeeRow());
      expect(c.kistiMode, KistiMode.perDraw);
      expect(c.drawAmount, isNull);
      expect(KistiMode.parse('weird'), KistiMode.perDraw);
      expect(KistiMode.daily.wire, 'daily');
      expect(KistiMode.perDraw.wire, 'per_draw');
      expect(Committee.columns, contains('kisti_mode'));
      expect(Committee.columns, contains('draw_amount'));
    });
  });

  group('CommitteeRepository', () {
    test('createCommittee daily sends kisti mode and draw amount', () async {
      final r = CapCommitteeRemote();
      await CommitteeRepository(r).createCommittee(
        name: 'দৈনিক',
        installment: 100,
        cadence: Cadence.everyNDays,
        cadenceValue: 10,
        firstDraw: DateTime(2027, 1, 10),
        unpaidRule: UnpaidRule.warn,
        kistiMode: KistiMode.daily,
        drawAmount: 10000,
      );
      expect(r.created!['p_kisti_mode'], 'daily');
      expect(r.created!['p_draw_amount'], 10000);
    });

    test('startCommittee sends the first draw as yyyy-MM-dd', () async {
      final r = CapCommitteeRemote();
      final n = await CommitteeRepository(r).startCommittee('c1', firstDraw: DateTime(2027, 1, 5));
      expect(n, 4);
      expectCall(r.calls.single, 'start_committee', {'p_committee': 'c1', 'p_first_draw': '2027-01-05'});
    });
  });

  group('KistiRepository daily', () {
    final from = DateTime(2027, 1, 1), to = DateTime(2027, 1, 10);

    test('dayKisti counts paid days per name and marks the chosen day', () async {
      final r = CapKistiRemote()
        ..status = [
          {'share_id': 's1', 'label': 'রহিম-১', 'member_id': 'm1', 'paid': true},
          {'share_id': 's2', 'label': 'করিম-১', 'member_id': 'm2', 'paid': true},
          {'share_id': 's3', 'label': 'সালমা-১', 'member_id': 'm3', 'paid': false},
        ]
        ..pub = [
          for (var i = 0; i < 10; i++)
            {
              'id': 'p1-$i',
              'share_id': 's1',
              'paid_on': '2027-01-10',
              'method': 'cash',
              'for_date': _ymd(DateTime(2027, 1, 1 + i)),
            },
          for (final d in [2, 3, 4])
            {
              'id': 'p2-$d',
              'share_id': 's2',
              'paid_on': '2027-01-04',
              'method': 'bkash',
              'for_date': _ymd(DateTime(2027, 1, d)),
            },
        ]
        ..priv = [
          {'id': 'p2-3', 'share_id': 's2', 'txn_id': 'T3', 'note': null},
        ]
        // counted on the server (round_paid_days), not from rows read here
        ..paidDayRows = [
          {'share_id': 's1', 'paid_days': 10},
          {'share_id': 's2', 'paid_days': 3},
        ];
      final l = await KistiRepository(r)
          .dayKisti(roundId: 'r1', day: DateTime(2027, 1, 3), from: from, to: to, myMemberId: 'm3');
      expect(r.publicReads, 0, reason: 'never reads every payment of the round (1000-row cap)');
      expect(r.dayReads, [('public', 'r1', DateTime(2027, 1, 3)), ('private', 'r1', DateTime(2027, 1, 3))]);
      expect(l.map((k) => k.shareId), ['s3', 's2', 's1'], reason: 'mine first, then by label');
      final by = {for (final k in l) k.shareId: k};
      expect(by['s1']!.paidDays, 10);
      expect(by['s2']!.paidDays, 3);
      expect(by['s3']!.paidDays, 0);
      for (final k in l) {
        expect(k.totalDays, 10);
      }
      expect(by['s1']!.paid, isTrue);
      expect(by['s2']!.paid, isTrue);
      expect(by['s3']!.paid, isFalse);
      expect(by['s2']!.payment!.id, 'p2-3');
      expect(by['s2']!.payment!.method, PayMethod.bkash);
      expect(by['s2']!.payment!.txnId, 'T3');
      expect(by['s2']!.payment!.forDate, DateTime(2027, 1, 3));
      expect(by['s3']!.payment, isNull);

      final other = await KistiRepository(r).dayKisti(roundId: 'r1', day: DateTime(2027, 1, 8), from: from, to: to);
      final o = {for (final k in other) k.shareId: k};
      expect(o['s1']!.paid, isTrue);
      expect(o['s2']!.paid, isFalse);
    });

    test('dayKisti paid days come from round_paid_days even past 1000 payments', () async {
      final r = CapKistiRemote()
        ..status = [
          for (var i = 0; i < 35; i++) {'share_id': 's$i', 'label': 'ক-$i', 'member_id': 'm', 'paid': false},
        ]
        ..paidDayRows = [
          for (var i = 0; i < 35; i++) {'share_id': 's$i', 'paid_days': 30},
        ];
      final l = await KistiRepository(r)
          .dayKisti(roundId: 'r1', day: DateTime(2027, 1, 3), from: DateTime(2027, 1, 1), to: DateTime(2027, 1, 30));
      expect(l.length, 35);
      expect(l.every((k) => k.paidDays == 30 && k.totalDays == 30), isTrue);
    });

    test('shareDays returns the paid days', () async {
      final r = CapKistiRemote()
        ..dayRows = [
          {'for_date': '2027-01-02'},
          {'for_date': '2027-01-05'},
        ];
      final days = await KistiRepository(r).shareDays(shareId: 's1', from: from, to: to);
      expect(days, {DateTime(2027, 1, 2), DateTime(2027, 1, 5)});
      expect(r.askedDays, ('s1', from, to));
    });

    test('recordDays sends the exact params', () async {
      final r = CapKistiRemote()..rpcResult = 3;
      final n = await KistiRepository(r).recordDays(
        shareId: 's1',
        from: DateTime(2027, 1, 2),
        to: DateTime(2027, 1, 4),
        paidOn: DateTime(2027, 1, 4),
        method: PayMethod.nagad,
        txn: ' ',
        note: 'ok',
      );
      expect(n, 3);
      expectCall(r.calls.single, 'record_payment_days', {
        'p_share': 's1',
        'p_from': '2027-01-02',
        'p_to': '2027-01-04',
        'p_paid_on': '2027-01-04',
        'p_method': 'nagad',
        'p_txn': null,
        'p_note': 'ok',
      });
    });

    test('recordDayBulk sends the exact params', () async {
      final r = CapKistiRemote()..rpcResult = 2;
      final n = await KistiRepository(r).recordDayBulk(
        committeeId: 'c1',
        day: DateTime(2027, 1, 3),
        shareIds: ['s1', 's2'],
        paidOn: DateTime(2027, 1, 3),
        method: PayMethod.cash,
      );
      expect(n, 2);
      expectCall(r.calls.single, 'record_day_bulk', {
        'p_committee': 'c1',
        'p_day': '2027-01-03',
        'p_shares': ['s1', 's2'],
        'p_paid_on': '2027-01-03',
        'p_method': 'cash',
      });
    });

    test('payment log entries carry for_date', () {
      final e = PaymentLogEntry.fromJson({
        'action': 'insert',
        'round_id': 'r1',
        'share_id': 's1',
        'amount': 100,
        'paid_on': '2027-01-03',
        'method': 'cash',
        'actor_id': 'u1',
        'at': '2027-01-03T10:00:00+00:00',
        'for_date': '2027-01-02',
      });
      expect(e.forDate, DateTime(2027, 1, 2));
      final old = PaymentLogEntry.fromJson({'action': 'insert', 'at': '2027-01-03T10:00:00+00:00'});
      expect(old.forDate, isNull);
    });
  });

  group('DrawRepository daily', () {
    test('collected maps the row', () async {
      final r = CapDrawRemote()
        ..rpcResult = [
          {'collected': 12000, 'carry': 2000, 'pot': 10000},
        ];
      final c = await DrawRepository(r).collected('r1');
      expect((c.collected, c.carry, c.pot), (12000, 2000, 10000));
      expectCall(r.calls.single, 'round_collected', {'p_round': 'r1'});
    });

    test('setRoundPot sends round and amount', () async {
      final r = CapDrawRemote();
      await DrawRepository(r).setRoundPot('r1', 9000);
      expectCall(r.calls.single, 'set_round_pot', {'p_round': 'r1', 'p_amount': 9000});
    });

    test('preview reads unpaid_days', () async {
      final r = CapDrawRemote()
        ..previewRows = [
          {'share_id': 's1', 'label': 'ক-১', 'eligible': true, 'unpaid': true, 'unpaid_days': 4},
          {'share_id': 's2', 'label': 'ক-২', 'eligible': true, 'unpaid': false, 'unpaid_days': 0},
        ];
      final l = await DrawRepository(r).preview('r1');
      expect(l.map((e) => e.unpaidDays), [4, 0]);
    });
  });

  group('roundPeriodProvider', () {
    RoundLite round(String id, int n, String date) =>
        RoundLite(id: id, number: n, scheduledDate: DateTime.parse(date), status: 'upcoming');

    ProviderContainer container({DateTime? startedAt}) {
      final c = Committee.fromJson(_committeeRow());
      return ProviderContainer(
        overrides: [
          committeeProvider('c1').overrideWith(
            (ref) async => Committee(
              id: c.id,
              name: c.name,
              installment: c.installment,
              cadence: c.cadence,
              cadenceValue: c.cadenceValue,
              firstDrawDate: c.firstDrawDate,
              unpaidRule: c.unpaidRule,
              joinCode: c.joinCode,
              status: c.status,
              isBlocked: c.isBlocked,
              managerId: c.managerId,
              startedAt: startedAt,
            ),
          ),
          roundsProvider('c1').overrideWith(
            (ref) async => [round('r3', 3, '2027-03-01'), round('r1', 1, '2027-01-10'), round('r2', 2, '2027-02-28')],
          ),
        ],
      );
    }

    test('round 1 starts on the Dhaka start day; later rounds the day after the previous draw', () async {
      final c = container(startedAt: DateTime.parse('2026-12-31T19:30:00Z'));
      addTearDown(c.dispose);
      final p1 = await c.read(roundPeriodProvider((committeeId: 'c1', roundId: 'r1')).future);
      expect((p1.from, p1.to), (DateTime(2027, 1, 1), DateTime(2027, 1, 10)));
      final p2 = await c.read(roundPeriodProvider((committeeId: 'c1', roundId: 'r2')).future);
      expect((p2.from, p2.to), (DateTime(2027, 1, 11), DateTime(2027, 2, 28)));
      final p3 = await c.read(roundPeriodProvider((committeeId: 'c1', roundId: 'r3')).future);
      expect((p3.from, p3.to), (DateTime(2027, 3, 1), DateTime(2027, 3, 1)));
    });
  });
}
