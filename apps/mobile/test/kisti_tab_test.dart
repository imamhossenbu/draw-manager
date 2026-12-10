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

/// Raw rows behind a real [KistiRepository]; records which rounds were asked for.
class FakeKistiRemote extends Fake implements KistiRemote {
  final asked = <String>[];
  Map<String, List<Map<String, dynamic>>> status = {};
  Map<String, List<Map<String, dynamic>>> pub = {};
  Map<String, List<Map<String, dynamic>>> priv = {};
  List<Map<String, dynamic>> log = [];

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
  Future<List<Map<String, dynamic>>> paymentLog(String committeeId, {int limit = 200}) async => log;
}

Map<String, dynamic> _s(String id, String label, String member, bool paid) =>
    {'share_id': id, 'label': label, 'member_id': member, 'paid': paid};

/// Members: me ('mine', user u-me, shares mine0 'করিম-১'), রহিম ('r', shares r0 'রহিম-১', r1 'রহিম-২').
/// Share ids follow member(): member id plus index.
final _members = [
  member('mine', 'করিম', userId: 'u-me', labels: ['করিম-১']),
  member('r', 'রহিম', userId: 'u-r', labels: ['রহিম-১', 'রহিম-২']),
];

final _rounds = [
  RoundLite(id: 'r1', number: 1, scheduledDate: DateTime(2026, 12, 10), status: 'drawn', pot: 15000),
  RoundLite(id: 'r2', number: 2, scheduledDate: DateTime(2027, 1, 10), status: 'upcoming', pot: 15000),
  RoundLite(id: 'r3', number: 3, scheduledDate: DateTime(2027, 2, 10), status: 'upcoming', pot: 15000),
];

FakeKistiRemote _remote() => FakeKistiRemote()
  ..status = {
    'r1': [_s('r0', 'রহিম-১', 'r', true), _s('r1', 'রহিম-২', 'r', true), _s('mine0', 'করিম-১', 'mine', true)],
    'r2': [_s('r0', 'রহিম-১', 'r', true), _s('r1', 'রহিম-২', 'r', false), _s('mine0', 'করিম-১', 'mine', true)],
    'r3': [_s('r0', 'রহিম-১', 'r', false), _s('r1', 'রহিম-২', 'r', false), _s('mine0', 'করিম-১', 'mine', false)],
  }
  ..pub = {
    'r2': [
      {'id': 'p1', 'share_id': 'r0', 'paid_on': '2027-01-05', 'method': 'bkash'},
      {'id': 'p2', 'share_id': 'mine0', 'paid_on': '2027-01-04', 'method': 'cash'},
    ],
  };

Future<FakeKistiRemote> pumpKisti(
  WidgetTester t, {
  Committee? c,
  String myRole = 'member',
  FakeKistiRemote? remote,
  List<RoundLite>? rounds,
}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = FakeRepo();
  when(() => repo.myMembership('c1'))
      .thenAnswer((_) async => MyMembership(id: 'mine', role: myRole, status: MemberStatus.approved));
  when(() => repo.members('c1')).thenAnswer((_) async => _members);
  when(() => repo.rounds('c1')).thenAnswer((_) async => rounds ?? _rounds);
  final r = remote ?? _remote();
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(fakeSession()),
      committeeRepositoryProvider.overrideWithValue(repo),
      kistiRepositoryProvider.overrideWithValue(KistiRepository(r)),
    ],
    child: MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: KistiTab(committee: c ?? committee(), isManager: myRole == 'manager')),
    ),
  ));
  await t.pumpAndSettle();
  return r;
}

/// Keys with arguments render as "key arg1 arg2" so a test can read the arguments; every other
/// key renders as itself (no translations loaded).
void _loadArgTemplates() {
  String tpl(String key, List<String> args) => [key, for (final a in args) '{$a}'].join(' ');
  Localization.load(const Locale('bn'), translations: Translations({
    'kisti': {
      'paidCount': tpl('kisti.paidCount', ['paid', 'total']),
      'roundChip': tpl('kisti.roundChip', ['n']),
      'perName': tpl('kisti.perName', ['amount']),
    },
  }));
}

Finder _textHas(String s) => find.byWidgetPredicate((w) => w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').contains(s));

void main() {
  setUp(_loadArgTemplates);
  tearDown(() => Localization.load(const Locale('bn')));

  testWidgets('kisti tab defaults to the current round and lists own share first', (t) async {
    final r = await pumpKisti(t);
    expect(r.asked, ['r2'], reason: 'smallest-number upcoming round');
    final mine = t.getTopLeft(find.text('করিম-১'));
    final other = t.getTopLeft(find.text('রহিম-১'));
    expect(mine.dy, lessThan(other.dy));
    expect(find.text('kisti.mine'), findsOneWidget);
  });

  testWidgets('finished committee defaults to the last round', (t) async {
    final r = await pumpKisti(t, rounds: [
      for (final x in _rounds)
        RoundLite(id: x.id, number: x.number, scheduledDate: x.scheduledDate, status: 'drawn', pot: x.pot),
    ]);
    expect(r.asked, ['r3']);
  });

  testWidgets('paid row shows date and method chip; unpaid shows বাকি', (t) async {
    await pumpKisti(t);
    expect(find.text('kisti.paid · ৫ জানু · kisti.method.bkash'), findsOneWidget);
    expect(find.text('kisti.paid · ৪ জানু · kisti.method.cash'), findsOneWidget);
    expect(find.text('kisti.due'), findsOneWidget);
  });

  testWidgets('paid without a payment row shows the bare paid chip', (t) async {
    final r = _remote()..pub = {};
    await pumpKisti(t, remote: r);
    expect(find.text('kisti.paid'), findsNWidgets(2));
  });

  testWidgets('header counts paid/total', (t) async {
    await pumpKisti(t);
    expect(find.text('kisti.paidCount ২ ৩'), findsOneWidget);
    expect(_textHas('kisti.perName ৫,০০০ ৳'), findsOneWidget);
  });

  testWidgets('switching round chip loads that round', (t) async {
    final r = await pumpKisti(t);
    await t.tap(find.text('kisti.roundChip ৩য়'));
    await t.pumpAndSettle();
    expect(r.asked.last, 'r3');
    expect(find.text('kisti.paidCount ০ ৩'), findsOneWidget);
    expect(find.text('kisti.due'), findsNWidgets(3));
  });

  testWidgets('the selected pill slides to the tapped round chip', (t) async {
    await pumpKisti(t);
    double pillLeft() => t.getRect(find.byType(AnimatedPositioned)).left;
    final chip2 = t.getRect(find.text('kisti.roundChip ২য়'));
    expect(pillLeft(), lessThan(chip2.left));
    final before = pillLeft();
    await t.tap(find.text('kisti.roundChip ৩য়'));
    await t.pumpAndSettle();
    expect(pillLeft(), greaterThan(before));
    expect(pillLeft(), lessThan(t.getRect(find.text('kisti.roundChip ৩য়')).left));
  });

  testWidgets('drawn round shows the locked note', (t) async {
    await pumpKisti(t);
    expect(find.text('kisti.drawnLocked'), findsNothing);
    await t.tap(find.text('kisti.roundChip ১ম'));
    await t.pumpAndSettle();
    expect(find.text('kisti.drawnLocked'), findsOneWidget);
  });

  testWidgets('member sees no manager actions', (t) async {
    await pumpKisti(t);
    expect(find.byIcon(Icons.add), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
  });

  testWidgets('tapping a paid row opens its details', (t) async {
    final r = _remote()
      ..priv = {
        'r2': [
          {'id': 'p2', 'share_id': 'mine0', 'txn_id': 'TX42', 'note': 'হাতে দিলাম'},
        ],
      };
    await pumpKisti(t, remote: r);
    await t.tap(find.text('করিম-১'));
    await t.pumpAndSettle();
    expect(find.text('kisti.detail.title'), findsOneWidget);
    expect(find.text('TX42'), findsOneWidget);
    expect(find.text('হাতে দিলাম'), findsOneWidget);
    expect(_textHas('৪ জানুয়ারি'), findsOneWidget);
  });

  testWidgets('log sheet maps actor ids to member names and shows old→new date for updates', (t) async {
    final r = _remote()
      ..log = [
        {
          'action': 'update', 'round_id': 'r2', 'share_id': 'r0', 'amount': 5000, //
          'paid_on': '2027-01-05', 'old_paid_on': '2027-01-06', 'method': 'bkash',
          'actor_id': 'u-gone', 'at': DateTime.now().toUtc().subtract(const Duration(hours: 2)).toIso8601String(),
        },
        {
          'action': 'insert', 'round_id': 'r2', 'share_id': 'mine0', 'amount': 5000, //
          'paid_on': '2027-01-04', 'method': 'cash',
          'actor_id': 'u-me', 'at': DateTime.now().toUtc().subtract(const Duration(days: 1)).toIso8601String(),
        },
        {
          'action': 'delete', 'round_id': 'r1', 'share_id': 'r1', 'amount': 5000, //
          'actor_id': 'u-me', 'at': DateTime.now().toUtc().subtract(const Duration(days: 3)).toIso8601String(),
        },
      ];
    await pumpKisti(t, remote: r);
    await t.tap(find.byKey(const ValueKey('kisti-history')));
    await t.pumpAndSettle();

    expect(find.text('kisti.log.title'), findsOneWidget);
    expect(find.text('রহিম-১ · kisti.roundChip ২য় · kisti.log.update ৫,০০০ ৳'), findsOneWidget);
    expect(find.text('৬ জানু → ৫ জানু'), findsOneWidget);
    expect(find.text('kisti.log.manager · ২ ঘণ্টা আগে'), findsOneWidget);
    expect(find.text('করিম-১ · kisti.roundChip ২য় · kisti.log.insert ৫,০০০ ৳'), findsOneWidget);
    expect(find.text('করিম · ১ দিন আগে'), findsOneWidget);
    // "this round" first: the 1st round's delete is hidden until "all".
    expect(_textHas('kisti.log.delete'), findsNothing);
    await t.tap(find.text('kisti.log.all'));
    await t.pumpAndSettle();
    expect(find.text('রহিম-২ · kisti.roundChip ১ম · kisti.log.delete ৫,০০০ ৳'), findsOneWidget);
  });

  testWidgets('setup committee shows empty state', (t) async {
    final r = await pumpKisti(t, c: committee(status: CommitteeStatus.setup));
    expect(find.text('kisti.setupEmpty'), findsOneWidget);
    expect(r.asked, isEmpty);
  });
}
