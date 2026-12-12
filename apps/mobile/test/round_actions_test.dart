import 'package:draw_manager/core/fmt.dart';
import 'package:draw_manager/features/draw/donut_wheel.dart';
import 'package:draw_manager/widgets/common.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'committee_shell_test.dart' show committee;
import 'draw_test_helpers.dart';

/// rd2 drawn a moment ago (won by রহিম-২), so it sits in the result card.
Map<String, dynamic> freshRd2({int cancelCount = 0, String? payoutOn, String? payoutMethod}) => roundRow(
  'rd2',
  2,
  today,
  status: 'drawn',
  winner: 'r1',
  winnerMember: 'r',
  drawnAt: DateTime.now(),
  eligible: const ['mine0', 'mine1', 'r1'],
  cancelCount: cancelCount,
  payoutOn: payoutOn,
  payoutMethod: payoutMethod,
);

List<Map<String, dynamic>> withRd2(Map<String, dynamic> rd2) {
  final rows = defaultRoundRows();
  rows[1] = rd2;
  return rows;
}

/// rd2 back to upcoming after a cancel (the server sets cancel_count to 1).
List<Map<String, dynamic>> cancelledRd2() => withRd2(roundRow('rd2', 2, today, cancelCount: 1));

Future<void> tapAndSettle(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> flushToast(WidgetTester t) async {
  await t.pump(kToastDuration + const Duration(seconds: 1));
  await t.pumpAndSettle();
}

/// The payout sheet's date field showing [text].
Finder sheetDate(String text) => find.descendant(of: find.byKey(const ValueKey('kisti-date')), matching: find.text(text));

/// [text] inside the open bottom sheet.
Finder sheetTitle(String text) => find.descendant(of: find.byType(BottomSheet), matching: find.text(text));

/// The default rounds, with rd1 (drawn weeks ago) not yet paid out.
List<Map<String, dynamic>> unpaidRd1() {
  final rows = defaultRoundRows();
  rows[0] = {...rows[0], 'payout_given_at': null, 'payout_method': null};
  return rows;
}

Finder dialogConfirm(String label) => find.widgetWithText(FilledButton, label);

void main() {
  setUp(loadDrawArgTemplates);
  tearDown(() => Localization.load(const Locale('bn')));

  testWidgets('date change sends the chosen date and toasts', (t) async {
    final remote = drawRemote();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: RoundsHolder(defaultRoundRows()));
    expect(find.byKey(const ValueKey('date-rd1')), findsNothing, reason: 'drawn rounds keep their date');

    await tapAndSettle(t, find.byKey(const ValueKey('date-rd3')));
    final cal = t.widget<CalendarSheet>(find.byType(CalendarSheet));
    final old = today.add(const Duration(days: 30));
    expect(cal.initial, old, reason: "starts on the round's date");
    expect(cal.first, today, reason: 'no day before today');

    final pick = old.day > 1 ? old.subtract(const Duration(days: 1)) : old.add(const Duration(days: 1));
    await tapAndSettle(t, find.byKey(CalendarSheet.dayKey(pick)));
    await tapAndSettle(t, find.text('calendar.choose'));
    expect(
      find.text('draw.dateConfirmBody ৩য় ${dateLong(old, bangla: true)} ${dateLong(pick, bangla: true)}'),
      findsOneWidget,
    );
    expect(remote.callsOf('set_round_date'), isEmpty, reason: 'nothing is sent before the confirm');

    await tapAndSettle(t, dialogConfirm('draw.dateConfirm'));
    expect(remote.callsOf('set_round_date'), [
      {'p_round': 'rd3', 'p_date': day(pick)},
    ]);
    expect(find.text('draw.dateChanged'), findsOneWidget);
    await flushToast(t);
  });

  testWidgets('cancel needs a reason; empty keeps confirm disabled', (t) async {
    final remote = drawRemote();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: RoundsHolder(withRd2(freshRd2())));
    await tapAndSettle(t, find.text('draw.cancelDraw'));
    expect(find.text('draw.cancelBody রহিম-২'), findsOneWidget);

    expect(t.widget<FilledButton>(dialogConfirm('draw.cancelConfirm')).onPressed, isNull);
    await t.enterText(find.byType(TextField), '   ');
    await t.pump();
    expect(t.widget<FilledButton>(dialogConfirm('draw.cancelConfirm')).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'ভুল');
    await t.pump();
    expect(t.widget<FilledButton>(dialogConfirm('draw.cancelConfirm')).onPressed, isNotNull);

    await tapAndSettle(t, find.text('draw.keep'));
    expect(remote.callsOf('cancel_draw'), isEmpty);
  });

  testWidgets('cancel sends the trimmed reason', (t) async {
    final rounds = RoundsHolder(withRd2(freshRd2()));
    final remote = drawRemote();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds);
    await tapAndSettle(t, find.text('draw.cancelDraw'));
    await t.enterText(find.byType(TextField), '  ভুল নাম  ');
    await t.pump();
    rounds.rows = cancelledRd2();
    await tapAndSettle(t, dialogConfirm('draw.cancelConfirm'));
    expect(remote.callsOf('cancel_draw'), [
      {'p_round': 'rd2', 'p_reason': 'ভুল নাম'},
    ]);
    expect(find.text('draw.cancelDraw'), findsNothing);
    expect(find.text('draw.spin'), findsOneWidget, reason: 'rd2 is upcoming again');
    await flushToast(t);
  });

  testWidgets('cancel button hidden when canCancel is false', (t) async {
    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: RoundsHolder(withRd2(freshRd2(cancelCount: 1))));
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expect(find.byKey(const ValueKey('payout')), findsOneWidget);
    expect(find.text('draw.cancelDraw'), findsNothing);
  });

  testWidgets('payout sheet starts on today and cash, and sends them', (t) async {
    final remote = drawRemote();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: RoundsHolder(withRd2(freshRd2())));
    await tapAndSettle(t, find.byKey(const ValueKey('payout')));
    expect(sheetTitle('draw.markPayout'), findsOneWidget);
    expect(sheetDate(dateLong(today, bangla: true)), findsOneWidget);
    expect(t.widget<OptionCard>(find.widgetWithText(OptionCard, 'kisti.method.cash')).selected, isTrue);
    expect(find.byType(OptionCard), findsNWidgets(6));
    expect(find.text('kisti.detail.txn'), findsNothing);

    await tapAndSettle(t, find.text('kisti.method.rocket'));
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(remote.callsOf('mark_payout'), [
      {'p_round': 'rd2', 'p_method': 'rocket', 'p_on': day(today)},
    ]);
    expect(find.text('draw.payoutDone'), findsOneWidget);
    await flushToast(t);
  });

  testWidgets('payout sheet preselects existing values when already paid out', (t) async {
    final yesterday = today.subtract(const Duration(days: 1));
    final remote = drawRemote();
    await pumpDraw(
      t,
      myRole: 'manager',
      remote: remote,
      rounds: RoundsHolder(withRd2(freshRd2(payoutOn: day(yesterday), payoutMethod: 'nagad'))),
    );
    expect(find.text('draw.markPayout'), findsNothing);
    await tapAndSettle(t, find.byKey(const ValueKey('payout')));
    expect(sheetTitle('draw.editPayout'), findsOneWidget, reason: 'the sheet is titled for a change');
    expect(sheetDate(dateLong(yesterday, bangla: true)), findsOneWidget);
    expect(t.widget<OptionCard>(find.widgetWithText(OptionCard, 'kisti.method.nagad')).selected, isTrue);
    expect(t.widget<OptionCard>(find.widgetWithText(OptionCard, 'kisti.method.cash')).selected, isFalse);

    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(remote.callsOf('mark_payout'), [
      {'p_round': 'rd2', 'p_method': 'nagad', 'p_on': day(yesterday)},
    ]);
    await flushToast(t);
  });

  testWidgets('server hint CANCEL_WINDOW_PASSED shows its message', (t) async {
    final remote = drawRemote()..rpcError = const PostgrestException(message: 'x', hint: 'CANCEL_WINDOW_PASSED');
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: RoundsHolder(withRd2(freshRd2())));
    await tapAndSettle(t, find.text('draw.cancelDraw'));
    await t.enterText(find.byType(TextField), 'ভুল');
    await t.pump();
    await tapAndSettle(t, dialogConfirm('draw.cancelConfirm'));
    expect(remote.callsOf('cancel_draw'), hasLength(1));
    expect(find.text('errors.hint.CANCEL_WINDOW_PASSED'), findsOneWidget);
    expect(find.text('draw.cancelDraw'), findsOneWidget, reason: 'the draw stands');
    await flushToast(t);
  });

  testWidgets('member sees none of these actions', (t) async {
    await pumpDraw(t, remote: drawRemote(), rounds: RoundsHolder(withRd2(freshRd2())));
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expect(find.text('draw.markPayout'), findsNothing);
    expect(find.text('draw.cancelDraw'), findsNothing);
    expect(find.text('draw.changeDate'), findsNothing);
    expect(find.byKey(const ValueKey('payout-rd1')), findsNothing);
    expect(find.byKey(const ValueKey('payout-rd2')), findsNothing);
    expect(find.text('draw.editPayout'), findsNothing);
  });

  testWidgets('blocked committee: the manager sees none of these actions', (t) async {
    await pumpDraw(
      t,
      c: committee(blocked: true),
      myRole: 'manager',
      remote: drawRemote(),
      rounds: RoundsHolder(withRd2(freshRd2())),
    );
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);
    expect(find.text('draw.markPayout'), findsNothing);
    expect(find.text('draw.cancelDraw'), findsNothing);
    expect(find.text('draw.changeDate'), findsNothing);
    expect(find.byKey(const ValueKey('payout-rd1')), findsNothing);
    expect(find.byKey(const ValueKey('payout-rd2')), findsNothing);
    expect(find.text('draw.editPayout'), findsNothing);
  });

  testWidgets('a cancel seen only by a refetch lets go of a stopped spin', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote()..onDraw = () => rounds.rows = withRd2(freshRd2());
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds);
    await t.tap(find.text('draw.spin'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 5300));
    await t.pumpAndSettle();
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsOneWidget);

    // Cancelled elsewhere; this phone only learns of it from a rejoin's refetch.
    rounds.rows = cancelledRd2();
    remote.join();
    await t.pumpAndSettle();
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsNothing);
    expect(find.text('draw.spin'), findsOneWidget, reason: 'back to the normal upcoming card');
    expect(t.widget<WheelSpinner>(find.byType(WheelSpinner)).segments.map((s) => s.shareId), ['mine0', 'mine1', 'r1']);
  });

  testWidgets('a cancel that lands mid-spin returns the card to upcoming', (t) async {
    final rounds = RoundsHolder(defaultRoundRows());
    final remote = drawRemote()..onDraw = () => rounds.rows = withRd2(freshRd2());
    final wheel = CountingWheelController();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: rounds, controller: wheel);
    await t.tap(find.text('draw.spin'));
    await t.pump();
    await t.pump();
    expect(wheel.spinning, isTrue);

    rounds.rows = cancelledRd2();
    remote.join();
    await t.pump();
    await t.pump(const Duration(milliseconds: 5300));
    await t.pumpAndSettle();
    expect(find.text('draw.won রহিম-২ ২৫,০০০ ৳'), findsNothing);
    expect(find.text('draw.spin'), findsOneWidget);
    expect(t.widget<DonutWheel>(find.byType(DonutWheel)).highlightShareId, isNull);
  });

  testWidgets('date change is offered on upcoming rows to the manager only', (t) async {
    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: RoundsHolder(defaultRoundRows()));
    expect(find.byKey(const ValueKey('date-rd2')), findsOneWidget);
    expect(find.byKey(const ValueKey('date-rd3')), findsOneWidget);
    expect(find.byKey(const ValueKey('date-rd1')), findsNothing);
    expect(find.text('draw.changeDate'), findsNWidgets(2));
  });

  testWidgets('manager marks payout from an older drawn row while the top card shows the next round', (t) async {
    final remote = drawRemote();
    await pumpDraw(t, myRole: 'manager', remote: remote, rounds: RoundsHolder(unpaidRd1()));
    expect(find.text('draw.spin'), findsOneWidget, reason: 'the top card is rd2, due today');
    expect(find.byKey(const ValueKey('payout')), findsNothing, reason: 'no result card');
    expect(find.byKey(const ValueKey('payout-rd2')), findsNothing, reason: 'upcoming rows have no payout');
    expect(find.byKey(const ValueKey('cancel-draw')), findsNothing);

    final pill = find.byKey(const ValueKey('payout-rd1'));
    expect(find.descendant(of: pill, matching: find.text('draw.markPayout')), findsOneWidget);
    await tapAndSettle(t, pill);
    expect(sheetTitle('draw.markPayout'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.method.bkash'));
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(remote.callsOf('mark_payout'), [
      {'p_round': 'rd1', 'p_method': 'bkash', 'p_on': day(today)},
    ]);
    await flushToast(t);
  });

  testWidgets('an older paid-out row offers to change the payout, starting from its values', (t) async {
    await pumpDraw(t, myRole: 'manager', remote: drawRemote(), rounds: RoundsHolder(defaultRoundRows()));
    final pill = find.byKey(const ValueKey('payout-rd1'));
    expect(find.descendant(of: pill, matching: find.text('draw.editPayout')), findsOneWidget);
    await tapAndSettle(t, pill);
    expect(sheetTitle('draw.editPayout'), findsOneWidget);
    expect(sheetDate(dateLong(DateTime(2026, 11, 12), bangla: true)), findsOneWidget);
    expect(t.widget<OptionCard>(find.widgetWithText(OptionCard, 'kisti.method.bkash')).selected, isTrue);
  });

  testWidgets('member sees no payout pill on drawn rows', (t) async {
    await pumpDraw(t, remote: drawRemote(), rounds: RoundsHolder(unpaidRd1()));
    expect(find.byKey(const ValueKey('payout-rd1')), findsNothing);
    expect(find.text('draw.markPayout'), findsNothing);
  });

  testWidgets('blocked manager sees no payout pill on drawn rows', (t) async {
    await pumpDraw(
      t,
      c: committee(blocked: true),
      myRole: 'manager',
      remote: drawRemote(),
      rounds: RoundsHolder(unpaidRd1()),
    );
    expect(find.byKey(const ValueKey('payout-rd1')), findsNothing);
    expect(find.text('draw.markPayout'), findsNothing);
  });
}
