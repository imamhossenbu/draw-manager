import 'dart:async';

import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/draw/donut_wheel.dart';
import 'package:draw_manager/widgets/common.dart' show SectionCard;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'committee_shell_test.dart' show committee, member;
import 'draw_test_helpers.dart';

/// rd2 as the server has it once drawn.
Map<String, dynamic> drawnRd2({String winner = 'r1', DateTime? at}) => roundRow(
  'rd2',
  2,
  today,
  status: 'drawn',
  winner: winner,
  winnerMember: winner.startsWith('mine') ? 'mine' : 'r',
  drawnAt: at ?? DateTime.now(),
  eligible: const ['mine0', 'mine1', 'r1'],
);

List<Map<String, dynamic>> withRd2(Map<String, dynamic> rd2) {
  final rows = defaultRoundRows();
  rows[1] = rd2;
  return rows;
}

Finder spinButton() => find.ancestor(of: find.text('draw.spin'), matching: find.byType(FilledButton));

Finder rd2Row() => find.byKey(const ValueKey('row-rd2'));
Finder inRd2(Finder f) => find.descendant(of: rd2Row(), matching: f);

/// While the wheel turns, rd2's row and card give nothing of the result away.
void expectRd2Hidden({required bool manager}) {
  expect(inRd2(find.text('draw.status.drawn')), findsNothing);
  expect(inRd2(find.text('draw.status.upcoming')), findsOneWidget);
  expect(inRd2(textHas(' · ')), findsNothing, reason: 'no winner line');
  expect(inRd2(find.text('draw.replay')), findsNothing);
  expect(find.byKey(const ValueKey('payout-rd2')), findsNothing);
  expect(find.text('draw.today'), findsOneWidget, reason: "the card keeps its date chip");
}

/// Once it stops, the row shows the draw.
void expectRd2Shown(String winnerLine, {required bool manager}) {
  expect(inRd2(find.text('draw.status.drawn')), findsOneWidget);
  expect(inRd2(find.text(winnerLine)), findsOneWidget);
  expect(inRd2(find.text('draw.replay')), findsOneWidget);
  expect(find.byKey(const ValueKey('payout-rd2')), manager ? findsOneWidget : findsNothing);
}

Future<void> settleSpin(WidgetTester t) async {
  await t.pump(const Duration(milliseconds: 5300));
  await t.pumpAndSettle();
}

void main() {
  setUp(loadDrawArgTemplates);
  tearDown(() => Localization.load(const Locale('bn')));

  testWidgets('manager draw: button → drawRound once → wheel spins → result card', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote()..onDraw = () => rounds.rows = withRd2(drawnRd2());
    final wheel = CountingWheelController();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds, controller: wheel);
    expect(find.text('draw.excluded সালমা'), findsOneWidget);
    expect(find.text('draw.today'), findsOneWidget);

    await t.tap(find.text('draw.spin'));
    await t.pump();
    await t.pump();
    expect(remote.callsOf('draw_round'), [
      {'p_round': 'rd2'},
    ]);
    expect(wheel.spins, ['r1']);
    expect(wheel.spinning, isTrue);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsNothing, reason: 'no result before the wheel stops');

    await settleSpin(t);
    expect(wheel.spinning, isFalse);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expect(find.text('draw.spin'), findsNothing);
    expect(t.widget<DonutWheel>(find.byType(DonutWheel)).highlightShareId, 'r1');
  });

  testWidgets('double tap draws once', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote()
      ..gate = Completer()
      ..onDraw = () => rounds.rows = withRd2(drawnRd2());
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds);
    await t.tap(find.text('draw.spin'));
    await t.tap(find.text('draw.spin'));
    await t.pump();
    expect(find.text('draw.spin'), findsNothing, reason: 'the button gives way to the wheel');
    remote.gate!.complete();
    await t.pump();
    await settleSpin(t);
    expect(remote.callsOf('draw_round'), hasLength(1));
  });

  testWidgets("own draw's realtime echo does not spin again, nor show the winner early", (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote()..gate = Completer();
    final wheel = CountingWheelController();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds, controller: wheel);
    await t.tap(find.text('draw.spin'));
    await t.pump();
    // The server has drawn and its echo (and a refetch) beat the rpc's answer.
    rounds.rows = withRd2(drawnRd2());
    remote.live!.add(drawnRd2());
    await t.pump();
    remote.join();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(rounds.rows[1]['status'], 'drawn');
    expect(wheel.spins, isEmpty);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsNothing, reason: 'no winner before the wheel spins');
    final waiting = t.widget<WheelSpinner>(find.byType(WheelSpinner));
    expect(waiting.restingWinner, isNull);
    expect(waiting.segments.map((s) => s.shareId), ['mine0', 'mine1', 'r1']);
    expect(t.widget<DonutWheel>(find.byType(DonutWheel)).highlightShareId, isNull);
    expectRd2Hidden(manager: true);

    remote.gate!.complete();
    await t.pump();
    await t.pump();
    expect(wheel.spins, ['r1']);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsNothing);
    expectRd2Hidden(manager: true);
    // ...or the echo comes in mid-spin, or after.
    remote.live!.add(drawnRd2());
    await t.pump();
    await t.pump();
    expectRd2Hidden(manager: true);
    await settleSpin(t);
    remote.live!.add(drawnRd2());
    await t.pumpAndSettle();
    expect(wheel.spins, ['r1']);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expectRd2Shown('রহিম-২ · রহিম', manager: true);
  });

  testWidgets('rounds are read again when the live channel reaches SUBSCRIBED', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote()..autoJoin = false;
    await pumpDraw(t, remote: remote, rounds: rounds);
    final before = rounds.fetches;
    await t.pumpAndSettle();
    expect(rounds.fetches, before, reason: 'listening is not joined yet');
    remote.join();
    await t.pumpAndSettle();
    expect(rounds.fetches, before + 1);
    // A rejoin on the same channel (Supabase reconnects on its own) reads them again too.
    remote.join();
    await t.pumpAndSettle();
    expect(rounds.fetches, before + 2);
  });

  testWidgets('a failed draw shows the friendly error and gives the button back', (t) async {
    final remote = drawRemote()..drawResult = 42; // not a share id
    final wheel = CountingWheelController();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: RoundsHolder(defaultRoundRows()), controller: wheel);
    await t.tap(find.text('draw.spin'));
    await t.pump();
    await t.pump();
    expect(wheel.spins, isEmpty);
    expect(find.text('draw.spin'), findsOneWidget);
    expect(find.text('errors.generic'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
  });

  testWidgets('live event from another device spins to the winner', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote();
    final wheel = CountingWheelController();
    await pumpDraw(t, remote: remote, rounds: rounds, controller: wheel);
    final before = rounds.fetches;

    rounds.rows = withRd2(drawnRd2(winner: 'mine1'));
    remote.live!.add(drawnRd2(winner: 'mine1'));
    await t.pump();
    await t.pump();
    expect(wheel.spins, ['mine1']);
    expect(wheel.spinning, isTrue);
    // The wheel keeps the names it started with while the refreshed data lands.
    expect(t.widget<WheelSpinner>(find.byType(WheelSpinner)).segments.map((s) => s.shareId), ['mine0', 'mine1', 'r1']);
    expect(rounds.fetches, greaterThan(before));
    await t.pump(const Duration(milliseconds: 300));
    expectRd2Hidden(manager: false);

    await settleSpin(t);
    expect(find.text('draw.won করিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expect(wheel.spins, ['mine1']);
    expectRd2Shown('করিম-২ · করিম', manager: false);
  });

  testWidgets('win history keeps the owner at draw time after the name is transferred', (t) async {
    // r0 (won rd1) and r1 (won rd2) were রহিম's at the draw; both now belong to সালমা.
    final moved = [
      member('mine', 'করিম', userId: 'u-me', labels: ['করিম-১', 'করিম-২']),
      const Member(id: 'r', userId: 'u-r', displayName: 'রহিম', role: 'member', status: MemberStatus.approved),
      Member(id: 's', userId: 'u-s', displayName: 'সালমা', role: 'member', status: MemberStatus.approved, shares: [
        const Share(id: 's0', memberId: 's', label: 'সালমা'),
        const Share(id: 'r0', memberId: 's', label: 'রহিম-১'),
        const Share(id: 'r1', memberId: 's', label: 'রহিম-২'),
      ]),
    ];
    final rounds = RoundsHolder(withRd2(drawnRd2(at: DateTime.now().subtract(const Duration(hours: 1)))));
    await pumpDraw(t, remote: drawRemote(), rounds: rounds, members: moved);
    expect(find.text('রহিম-১ · রহিম'), findsOneWidget);
    expect(find.text('রহিম-২ · রহিম'), findsOneWidget);
    expect(find.text('রহিম-১ · সালমা'), findsNothing, reason: 'the current owner is not the winner');
    expect(find.text('রহিম-২ · সালমা'), findsNothing);
    // The result card under the wheel too.
    final result = find.ancestor(of: find.text('draw.won রহিম-২ ২৫,০০০ ৳'), matching: find.byType(SectionCard));
    expect(find.descendant(of: result, matching: find.text('রহিম')), findsOneWidget);
    // And the replay.
    await t.tap(find.descendant(of: find.byKey(const ValueKey('row-rd1')), matching: find.text('draw.replay')));
    await t.pump();
    await t.pump();
    await settleSpin(t);
    expect(find.text('draw.won রহিম-১ ২৫,০০০ ৳'), findsOneWidget);
    expect(find.text('রহিম'), findsNWidgets(2), reason: 'result card and replay sheet');
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();

    // A round with no winner member falls back to the share's owner now.
    final legacy = withRd2(drawnRd2(at: DateTime.now().subtract(const Duration(hours: 1))));
    legacy[0] = {...legacy[0], 'winner_member_id': null};
    await pumpDraw(t, remote: drawRemote(), rounds: RoundsHolder(legacy), members: moved);
    expect(find.text('রহিম-১ · সালমা'), findsOneWidget);
  });

  testWidgets('opening an already drawn round shows the result without spinning', (t) async {
    final rounds = RoundsHolder(withRd2(drawnRd2(at: DateTime.now().subtract(const Duration(hours: 1)))));
    final wheel = CountingWheelController();
    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: rounds, controller: wheel);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expect(t.widget<WheelSpinner>(find.byType(WheelSpinner)).restingWinner, 'r1');
    expect(wheel.spins, isEmpty);
    expect(find.text('draw.spin'), findsNothing);
  });

  testWidgets('gate reasons: tooEarly and notNext disable the button and say why', (t) async {
    final early = defaultRoundRows();
    early[1] = roundRow('rd2', 2, today.add(const Duration(days: 3)));
    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: RoundsHolder(early));
    expect(find.text('draw.gate.tooEarly'), findsOneWidget);
    expect(find.text('draw.daysLeft ৩'), findsOneWidget);
    expect(t.widget<FilledButton>(spinButton()).onPressed, isNull);

    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: RoundsHolder(defaultRoundRows()));
    expect(t.widget<FilledButton>(spinButton()).onPressed, isNotNull);
    expect(find.text('draw.gate.notNext'), findsNothing);
    await t.tap(find.text('draw.roundTitle ৩য়'));
    await t.pumpAndSettle();
    expect(find.text('draw.gate.notNext'), findsOneWidget);
    expect(t.widget<FilledButton>(spinButton()).onPressed, isNull);
  });

  testWidgets('member sees the wheel but no draw button; neither does a blocked manager', (t) async {
    await pumpDraw(t, remote: drawRemote(), rounds: RoundsHolder(defaultRoundRows()));
    expect(find.byType(WheelSpinner), findsOneWidget);
    expect(find.text('draw.spin'), findsNothing);

    await pumpDraw(
      t,
      c: committee(blocked: true),
      myRole: 'manager',
      remote: drawRemote(),
      rounds: RoundsHolder(defaultRoundRows()),
    );
    expect(find.byType(WheelSpinner), findsOneWidget);
    expect(find.text('draw.spin'), findsNothing);
  });

  testWidgets('exclude rule lists unpaid shares outside the wheel; warn rule marks them on the wheel', (t) async {
    await pumpDraw(t, remote: drawRemote(), rounds: RoundsHolder(defaultRoundRows()));
    var segs = t.widget<WheelSpinner>(find.byType(WheelSpinner)).segments;
    expect(segs.map((s) => s.shareId), ['mine0', 'mine1', 'r1']);
    expect(segs.any((s) => s.unpaid), isFalse);
    expect(find.text('draw.excluded সালমা'), findsOneWidget);
    expect(find.text('draw.onWheel ৩'), findsOneWidget);

    final warn = drawRemote();
    warn.previews['rd2'] = [
      pool('mine0', 'করিম-১'),
      pool('mine1', 'করিম-২'),
      pool('r1', 'রহিম-২'),
      pool('s0', 'সালমা', unpaid: true),
    ];
    await pumpDraw(t, remote: warn, rounds: RoundsHolder(defaultRoundRows()));
    segs = t.widget<WheelSpinner>(find.byType(WheelSpinner)).segments;
    expect(segs.map((s) => s.shareId), ['mine0', 'mine1', 'r1', 's0']);
    expect(segs.last.unpaid, isTrue);
    expect(textHas('draw.excluded'), findsNothing);
    expect(find.text('draw.unpaidWarn'), findsOneWidget);
  });

  testWidgets('cancel event shows info toast and refreshes', (t) async {
    final rounds = RoundsHolder(withRd2(drawnRd2(at: DateTime.now().subtract(const Duration(hours: 1)))));
    final remote = drawRemote();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds);
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    final before = rounds.fetches;

    rounds.rows = defaultRoundRows();
    remote.live!.add(roundRow('rd2', 2, today, cancelCount: 1));
    await t.pump();
    await t.pump();
    expect(find.text('draw.cancelledToast'), findsOneWidget);
    await t.pumpAndSettle();
    expect(rounds.fetches, greaterThan(before));
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsNothing);
    expect(find.text('draw.spin'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
  });

  testWidgets('result card stacks payout above cancel, each full width', (t) async {
    final rounds = RoundsHolder(withRd2(drawnRd2(at: DateTime.now().subtract(const Duration(hours: 1)))));
    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: rounds);
    final payout = find.byKey(const ValueKey('payout'));
    final cancel = find.byKey(const ValueKey('cancel-draw'));
    expect(payout, findsOneWidget);
    expect(cancel, findsOneWidget);
    expect(t.getTopLeft(payout).dy, lessThan(t.getTopLeft(cancel).dy));
    expect(t.getTopLeft(payout).dx, t.getTopLeft(cancel).dx);
    expect(t.getSize(payout).width, t.getSize(cancel).width);
  });

  testWidgets('round list shows payout chip, cancelled-draw line and replay', (t) async {
    await pumpDraw(t, remote: drawRemote(), rounds: RoundsHolder(defaultRoundRows()));
    expect(find.text('draw.paidOut · ১২ নভে · kisti.method.bkash'), findsOneWidget);
    expect(find.text('draw.cancelledLine সালমা ভুল হয়েছিল'), findsOneWidget);
    expect(find.text('draw.status.drawn'), findsOneWidget);
    expect(find.text('draw.status.upcoming'), findsNWidgets(2));
    expect(find.text('রহিম-১ · রহিম'), findsOneWidget);

    await t.tap(find.text('draw.replay'));
    await t.pump();
    await t.pump();
    expect(find.byType(WheelSpinner), findsNWidgets(2));
    final replay = find.byType(WheelSpinner).last;
    expect(t.widget<WheelSpinner>(replay).segments.map((s) => s.shareId), allShares);
    await settleSpin(t);
    expect(t.widget<DonutWheel>(find.byType(DonutWheel).last).highlightShareId, 'r0');
    expect(find.text('draw.won রহিম-১ ২৫,০০০ ৳'), findsOneWidget);
  });

  testWidgets('finished committee shows all-done card', (t) async {
    final rows = [
      for (final (i, id) in ['rd1', 'rd2', 'rd3'].indexed)
        roundRow(
          id,
          i + 1,
          DateTime(2026, 9 + i, 10),
          status: 'drawn',
          winner: allShares[i],
          drawnAt: DateTime.utc(2026, 9 + i, 10, 14),
          eligible: allShares.sublist(i),
        ),
    ];
    await pumpDraw(
      t,
      c: committee(status: CommitteeStatus.finished),
      myRole: 'manager',
      remote: drawRemote(),
      rounds: RoundsHolder(rows),
    );
    expect(find.text('draw.allDone'), findsOneWidget);
    expect(find.byType(WheelSpinner), findsNothing);
    expect(find.text('draw.spin'), findsNothing);
    expect(find.text('draw.replay'), findsNWidgets(3));
  });

  testWidgets('the live channel closes in the background and reopens with a refetch on resume', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote();
    await pumpDraw(t, remote: remote, rounds: rounds);
    expect(remote.listens, 1);
    expect(remote.cancels, 0);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await t.pumpAndSettle();
    expect(remote.cancels, 1);

    final before = rounds.fetches;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    expect(remote.listens, 2);
    expect(rounds.fetches, greaterThan(before));

    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    expect(remote.cancels, 2, reason: 'closed on dispose');
  });
}
