import 'dart:async';

import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/kisti/kisti_providers.dart';
import 'package:draw_manager/features/kisti/kisti_repository.dart';
import 'package:draw_manager/features/kisti/kisti_tab.dart';
import 'package:draw_manager/features/session/session_controller.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'committee_shell_test.dart' show FakeRepo, committee, fakeSession, member;

/// Raw rows behind a real [KistiRepository]; records which rounds were asked for and every rpc.
class FakeKistiRemote extends Fake implements KistiRemote {
  final asked = <String>[];
  Map<String, List<Map<String, dynamic>>> status = {};
  Map<String, List<Map<String, dynamic>>> pub = {};
  Map<String, List<Map<String, dynamic>>> priv = {};
  List<Map<String, dynamic>> log = [];

  /// Every rpc call, in order: (function, params).
  final calls = <(String, Map<String, dynamic>)>[];

  /// Thrown by every rpc when set.
  Object? rpcError;

  /// What record_payments_bulk returns; defaults to the number of shares sent.
  int? bulkCount;

  /// When set, every rpc waits for it.
  Completer<void>? gate;

  /// `payments_public` for_date rows per share (daily committees).
  Map<String, List<Map<String, dynamic>>> dayRows = {};

  /// What record_payment_days returns; defaults to every day of the range.
  int? daysCount;

  @override
  Future<List<Map<String, dynamic>>> roundStatus(String roundId) async {
    asked.add(roundId);
    return status[roundId] ?? [];
  }

  @override
  Future<List<Map<String, dynamic>>> publicPayments(String roundId) async => pub[roundId] ?? [];
  @override
  Future<List<Map<String, dynamic>>> privatePayments(String roundId) async => priv[roundId] ?? [];
  @override
  Future<List<Map<String, dynamic>>> dayPublicPayments(String roundId, DateTime day) async => [
    for (final p in pub[roundId] ?? const <Map<String, dynamic>>[])
      if (_onDay(p, day)) p,
  ];
  @override
  Future<List<Map<String, dynamic>>> dayPrivatePayments(String roundId, DateTime day) async {
    final ids = {
      for (final p in pub[roundId] ?? const <Map<String, dynamic>>[])
        if (_onDay(p, day)) p['id'],
    };
    return [
      for (final p in priv[roundId] ?? const <Map<String, dynamic>>[])
        if (ids.contains(p['id'])) p,
    ];
  }

  /// round_paid_days, worked out from [pub] like the server does.
  @override
  Future<List<Map<String, dynamic>>> paidDays(String roundId) async {
    final days = <String, Set<String>>{};
    for (final p in pub[roundId] ?? const <Map<String, dynamic>>[]) {
      final f = p['for_date'];
      if (f != null) (days[p['share_id'] as String] ??= {}).add(f as String);
    }
    return [
      for (final e in days.entries) {'share_id': e.key, 'paid_days': e.value.length},
    ];
  }

  static bool _onDay(Map<String, dynamic> p, DateTime day) {
    final f = p['for_date'];
    if (f == null) return false;
    final d = DateTime.parse(f as String);
    return d.year == day.year && d.month == day.month && d.day == day.day;
  }

  @override
  Future<List<Map<String, dynamic>>> shareDayRows(String shareId, DateTime from, DateTime to) async => [
    for (final r in dayRows[shareId] ?? const <Map<String, dynamic>>[])
      if (!DateTime.parse(r['for_date'] as String).isBefore(from) &&
          !DateTime.parse(r['for_date'] as String).isAfter(to))
        r,
  ];
  @override
  Future<List<Map<String, dynamic>>> paymentLog(String committeeId, {int limit = 200}) async => log;

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    if (gate != null) await gate!.future;
    if (rpcError != null) throw rpcError!;
    return switch (fn) {
      'record_payment' => 'new-pay',
      'record_payments_bulk' || 'record_day_bulk' => bulkCount ?? (params['p_shares'] as List).length,
      'record_payment_days' =>
        daysCount ??
            DateTime.parse(params['p_to'] as String).difference(DateTime.parse(params['p_from'] as String)).inDays + 1,
      _ => null,
    };
  }

  List<Map<String, dynamic>> callsOf(String fn) => [
    for (final c in calls)
      if (c.$1 == fn) c.$2,
  ];
}

Map<String, dynamic> kistiStatus(String id, String label, String member, bool paid) => {
  'share_id': id,
  'label': label,
  'member_id': member,
  'paid': paid,
};

/// Members: me ('mine', user u-me, shares mine0 'করিম-১'), রহিম ('r', shares r0 'রহিম-১', r1 'রহিম-২').
/// Share ids follow member(): member id plus index.
final kistiMembers = [
  member('mine', 'করিম', userId: 'u-me', labels: ['করিম-১']),
  member('r', 'রহিম', userId: 'u-r', labels: ['রহিম-১', 'রহিম-২']),
];

final kistiRounds = [
  RoundLite(id: 'r1', number: 1, scheduledDate: DateTime(2026, 12, 10), status: 'drawn', pot: 15000),
  RoundLite(id: 'r2', number: 2, scheduledDate: DateTime(2027, 1, 10), status: 'upcoming', pot: 15000),
  RoundLite(id: 'r3', number: 3, scheduledDate: DateTime(2027, 2, 10), status: 'upcoming', pot: 15000),
];

/// r1: all paid (no payment rows); r2: রহিম-২ due, the other two paid; r3: all due.
FakeKistiRemote kistiRemote() => FakeKistiRemote()
  ..status = {
    'r1': [
      kistiStatus('r0', 'রহিম-১', 'r', true),
      kistiStatus('r1', 'রহিম-২', 'r', true),
      kistiStatus('mine0', 'করিম-১', 'mine', true),
    ],
    'r2': [
      kistiStatus('r0', 'রহিম-১', 'r', true),
      kistiStatus('r1', 'রহিম-২', 'r', false),
      kistiStatus('mine0', 'করিম-১', 'mine', true),
    ],
    'r3': [
      kistiStatus('r0', 'রহিম-১', 'r', false),
      kistiStatus('r1', 'রহিম-২', 'r', false),
      kistiStatus('mine0', 'করিম-১', 'mine', false),
    ],
  }
  ..pub = {
    'r2': [
      {'id': 'p1', 'share_id': 'r0', 'paid_on': '2027-01-05', 'method': 'bkash'},
      {'id': 'p2', 'share_id': 'mine0', 'paid_on': '2027-01-04', 'method': 'cash'},
    ],
  };

/// A [FakeRepo] answering for committee c1 with [kistiMembers] and [rounds].
FakeRepo kistiCommitteeRepo({String myRole = 'member', List<RoundLite>? rounds}) {
  final repo = FakeRepo();
  when(() => repo.myMembership('c1'))
      .thenAnswer((_) async => MyMembership(id: 'mine', role: myRole, status: MemberStatus.approved));
  when(() => repo.members('c1')).thenAnswer((_) async => kistiMembers);
  when(() => repo.rounds('c1')).thenAnswer((_) async => rounds ?? kistiRounds);
  return repo;
}

Future<FakeKistiRemote> pumpKisti(
  WidgetTester t, {
  Committee? c,
  String myRole = 'member',
  FakeKistiRemote? remote,
  List<RoundLite>? rounds,
  FakeRepo? repo,
  DateTime Function()? clock,
}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final r = remote ?? kistiRemote();
  await t.pumpWidget(
    ProviderScope(
      overrides: [
        sessionProvider.overrideWithValue(fakeSession()),
        committeeRepositoryProvider.overrideWithValue(repo ?? kistiCommitteeRepo(myRole: myRole, rounds: rounds)),
        kistiRepositoryProvider.overrideWithValue(KistiRepository(r)),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: KistiTab(committee: c ?? committee(), isManager: myRole == 'manager', clock: clock ?? DateTime.now),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return r;
}

/// Keys with arguments render as "key arg1 arg2" so a test can read the arguments; every other
/// key renders as itself (no translations loaded).
void loadKistiArgTemplates() {
  String tpl(String key, List<String> args) => [key, for (final a in args) '{$a}'].join(' ');
  Localization.load(
    const Locale('bn'),
    translations: Translations({
      'kisti': {
        'paidCount': tpl('kisti.paidCount', ['paid', 'total']),
        'roundChip': tpl('kisti.roundChip', ['n']),
        'perName': tpl('kisti.perName', ['amount']),
        'recordN': tpl('kisti.recordN', ['n']),
        'bulkDone': tpl('kisti.bulkDone', ['n']),
        'deleteTitle': tpl('kisti.deleteTitle', ['label']),
        'log': {
          'methodNow': tpl('kisti.log.methodNow', ['method']),
        },
        'daily': {
          'dayPaid': tpl('kisti.daily.dayPaid', ['n', 'total']),
          'roundTotal': tpl('kisti.daily.roundTotal', ['paid', 'total']),
          'perDay': tpl('kisti.daily.perDay', ['amount']),
          'days': tpl('kisti.daily.days', ['paid', 'total']),
          'forDate': tpl('kisti.daily.forDate', ['date']),
          'recordRange': tpl('kisti.daily.recordRange', ['k']),
          'rangeSheet': tpl('kisti.daily.rangeSheet', ['label', 'k']),
          'recorded': tpl('kisti.daily.recorded', ['n']),
          'recordedSkipped': tpl('kisti.daily.recordedSkipped', ['n', 'm']),
        },
        'sheet': {
          'record': tpl('kisti.sheet.record', ['label']),
          'bulk': tpl('kisti.sheet.bulk', ['n']),
        },
      },
    }),
  );
}

Finder textHas(String s) =>
    find.byWidgetPredicate((w) => w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').contains(s));
