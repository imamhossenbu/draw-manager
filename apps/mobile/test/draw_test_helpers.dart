import 'dart:async';

import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/draw/donut_wheel.dart';
import 'package:draw_manager/features/draw/draw_logic.dart';
import 'package:draw_manager/features/draw/draw_providers.dart';
import 'package:draw_manager/features/draw/draw_repository.dart';
import 'package:draw_manager/features/draw/draw_tab.dart';
import 'package:draw_manager/features/session/session_controller.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'committee_shell_test.dart' show FakeRepo, committee, fakeSession, member;

/// Raw rows behind a real [DrawRepository]. Every `roundUpdates` call opens a fresh stream
/// ([live] is the latest); [listens] and [cancels] count the channel opening and closing.
class FakeDrawRemote extends Fake implements DrawRemote {
  Map<String, List<Map<String, dynamic>>> previews = {};
  List<Map<String, dynamic>> cancelled = [];
  final previewAsked = <String>[];
  final calls = <(String, Map<String, dynamic>)>[];

  /// What draw_round returns (the winner share id).
  Object? drawResult = 'r1';

  /// Runs inside draw_round, before it returns (the server's side effects).
  void Function()? onDraw;

  /// Runs inside transfer_share, before it returns.
  void Function()? onTransfer;

  /// When set, every rpc waits for it.
  Completer<void>? gate;

  /// When set, every rpc throws it (after being recorded).
  Object? rpcError;

  /// What round_collected returns per round id (collected, carry, pot).
  Map<String, Map<String, dynamic>> collected = {};

  /// When set, round_collected throws it (other rpcs still answer).
  Object? collectedError;

  int listens = 0;
  int cancels = 0;
  StreamController<Map<String, dynamic>>? live;

  /// Report the channel joined as soon as it is listened to (like SUBSCRIBED from Supabase).
  bool autoJoin = true;

  /// The channel reaches SUBSCRIBED.
  void join() => live!.add(roundsJoinedRecord);

  @override
  Future<List<Map<String, dynamic>>> preview(String roundId) async {
    previewAsked.add(roundId);
    return previews[roundId] ?? [];
  }

  @override
  Future<List<Map<String, dynamic>>> cancelledDraws(String committeeId) async => cancelled;

  @override
  Stream<Map<String, dynamic>> roundUpdates(String committeeId) {
    late final StreamController<Map<String, dynamic>> c;
    c = StreamController<Map<String, dynamic>>(
      onListen: () {
        listens++;
        if (autoJoin) c.add(roundsJoinedRecord);
      },
      onCancel: () => cancels++,
    );
    live = c;
    return c.stream;
  }

  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    if (gate != null) await gate!.future;
    if (rpcError != null) throw rpcError!;
    if (fn == 'draw_round') onDraw?.call();
    if (fn == 'transfer_share') onTransfer?.call();
    if (fn == 'round_collected') {
      if (collectedError != null) throw collectedError!;
      return [collected[params['p_round']]!];
    }
    return fn == 'draw_round' ? drawResult : null;
  }

  List<Map<String, dynamic>> callsOf(String fn) => [
    for (final c in calls)
      if (c.$1 == fn) c.$2,
  ];
}

/// Counts spins while still driving the real wheel.
class CountingWheelController extends WheelSpinnerController {
  final spins = <String>[];

  @override
  Future<void> spinTo(String shareId) {
    spins.add(shareId);
    return super.spinTo(shareId);
  }
}

/// করিম (me): mine0 করিম-১, mine1 করিম-২; রহিম: r0 রহিম-১, r1 রহিম-২; সালমা: s0 সালমা.
final drawMembers = [
  member('mine', 'করিম', userId: 'u-me', labels: ['করিম-১', 'করিম-২']),
  member('r', 'রহিম', userId: 'u-r', labels: ['রহিম-১', 'রহিম-২']),
  member('s', 'সালমা', userId: 'u-s', labels: ['সালমা']),
];

DateTime get today => dhakaToday(DateTime.now().toUtc());

String day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A rounds row as the server (and Realtime's `newRecord`) sends it.
Map<String, dynamic> roundRow(
  String id,
  int number,
  DateTime date, {
  String status = 'upcoming',
  String? winner,
  String? winnerMember,
  DateTime? drawnAt,
  List<String>? eligible,
  int cancelCount = 0,
  String? payoutOn,
  String? payoutMethod,
  int pot = 25000,
}) => {
  'id': id,
  'committee_id': 'c1',
  'number': number,
  'scheduled_date': day(date),
  'status': status,
  'pot': pot,
  'winner_share_id': winner,
  'winner_member_id': winnerMember,
  'drawn_at': drawnAt?.toUtc().toIso8601String(),
  'drawn_by': null,
  'eligible_share_ids': eligible,
  'cancel_count': cancelCount,
  'payout_given_at': payoutOn,
  'payout_method': payoutMethod,
};

const allShares = ['mine0', 'mine1', 'r0', 'r1', 's0'];

/// rd1: drawn long ago (won by r0, paid out by bKash, one cancelled draw); rd2: due today;
/// rd3: next month.
List<Map<String, dynamic>> defaultRoundRows() => [
  roundRow(
    'rd1',
    1,
    DateTime(2026, 11, 10),
    status: 'drawn',
    winner: 'r0',
    winnerMember: 'r',
    drawnAt: DateTime.utc(2026, 11, 10, 14),
    eligible: allShares,
    cancelCount: 1,
    payoutOn: '2026-11-12',
    payoutMethod: 'bkash',
  ),
  roundRow('rd2', 2, today),
  roundRow('rd3', 3, today.add(const Duration(days: 30))),
];

Map<String, dynamic> pool(String id, String label, {bool eligible = true, bool unpaid = false, int? unpaidDays}) => {
  'share_id': id,
  'label': label,
  'eligible': eligible,
  'unpaid': unpaid,
  'unpaid_days': ?unpaidDays,
};

/// rd2 under the exclude rule: সালমা has not paid and is off the wheel.
FakeDrawRemote drawRemote() => FakeDrawRemote()
  ..previews = {
    'rd2': [
      pool('mine0', 'করিম-১'),
      pool('mine1', 'করিম-২'),
      pool('r1', 'রহিম-২'),
      pool('s0', 'সালমা', eligible: false, unpaid: true),
    ],
    'rd3': [
      pool('mine0', 'করিম-১'),
      pool('mine1', 'করিম-২'),
      pool('r1', 'রহিম-২'),
      pool('s0', 'সালমা', eligible: false, unpaid: true),
    ],
  }
  ..cancelled = [
    {
      'round_id': 'rd1',
      'winner_share_id': 's0',
      'drawn_at': '2026-11-10T13:00:00+00:00',
      'cancelled_at': '2026-11-10T13:30:00+00:00',
      'reason': 'ভুল হয়েছিল',
      'eligible_share_ids': allShares,
    },
  ];

/// The rows `rounds()` returns now; tests change it to play the server.
class RoundsHolder {
  RoundsHolder(this.rows);
  List<Map<String, dynamic>> rows;
  int fetches = 0;
}

FakeRepo drawCommitteeRepo(RoundsHolder rounds, {String myRole = 'member', List<Member>? members}) {
  final repo = FakeRepo();
  when(() => repo.myMembership('c1'))
      .thenAnswer((_) async => MyMembership(id: 'mine', role: myRole, status: MemberStatus.approved));
  when(() => repo.members('c1')).thenAnswer((_) async => members ?? drawMembers);
  when(() => repo.rounds('c1')).thenAnswer((_) async {
    rounds.fetches++;
    return [for (final r in rounds.rows) RoundLite.fromJson(r)];
  });
  return repo;
}

List<Override> drawOverrides(FakeRepo repo, FakeDrawRemote remote) => [
  sessionProvider.overrideWithValue(fakeSession()),
  committeeRepositoryProvider.overrideWithValue(repo),
  drawRepositoryProvider.overrideWithValue(DrawRepository(remote)),
];

Future<void> pumpDraw(
  WidgetTester t, {
  Committee? c,
  String myRole = 'member',
  required FakeDrawRemote remote,
  required RoundsHolder rounds,
  WheelSpinnerController? controller,
  List<Member>? members,
}) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(
      overrides: drawOverrides(drawCommitteeRepo(rounds, myRole: myRole, members: members), remote),
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: DrawTab(committee: c ?? committee(), isManager: myRole == 'manager', wheelController: controller),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
}

/// Keys with arguments render as "key arg1 arg2"; every other key renders as itself.
void loadDrawArgTemplates() {
  String tpl(String key, List<String> args) => [key, for (final a in args) '{$a}'].join(' ');
  Localization.load(
    const Locale('bn'),
    translations: Translations({
      'draw': {
        'roundTitle': tpl('draw.roundTitle', ['n']),
        'resultTitle': tpl('draw.resultTitle', ['n']),
        'daysLeft': tpl('draw.daysLeft', ['n']),
        'daysLate': tpl('draw.daysLate', ['n']),
        'pot': tpl('draw.pot', ['amount']),
        'onWheel': tpl('draw.onWheel', ['n']),
        'excluded': tpl('draw.excluded', ['names']),
        'won': tpl('draw.won', ['label', 'amount']),
        'cancelledLine': tpl('draw.cancelledLine', ['label', 'reason']),
        'dateConfirmBody': tpl('draw.dateConfirmBody', ['n', 'old', 'new']),
        'cancelBody': tpl('draw.cancelBody', ['label']),
        'daily': {
          'progress': tpl('draw.daily.progress', ['collected', 'pot']),
          'carry': tpl('draw.daily.carry', ['carry']),
          'shortBody': tpl('draw.daily.shortBody', ['short']),
          'daysDue': tpl('draw.daily.daysDue', ['name', 'n']),
          'unpaidWarn': tpl('draw.daily.unpaidWarn', ['names']),
          'potBody': tpl('draw.daily.potBody', ['n']),
        },
      },
    }),
  );
}

Finder textHas(String s) =>
    find.byWidgetPredicate((w) => w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').contains(s));
