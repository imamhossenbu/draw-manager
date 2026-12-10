import 'dart:async';

import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/kisti/kisti_tab.dart';
import 'package:draw_manager/widgets/common.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'committee_shell_test.dart' show committee;
import 'kisti_test_helpers.dart';

Future<FakeKistiRemote> pumpManager(WidgetTester t, {FakeKistiRemote? remote, Committee? c}) =>
    pumpKisti(t, myRole: 'manager', remote: remote, c: c);

Future<void> openRound(WidgetTester t, String chip) async {
  await t.tap(find.text('kisti.roundChip $chip'));
  await t.pumpAndSettle();
}

Future<void> tapAndSettle(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

/// Lets a toast run out so no timer is left pending.
Future<void> flushToast(WidgetTester t) async {
  await t.pump(kToastDuration + const Duration(seconds: 1));
  await t.pumpAndSettle();
}

void main() {
  setUp(loadKistiArgTemplates);
  tearDown(() => Localization.load(const Locale('bn')));

  testWidgets('manager taps unpaid rows to select and bulk-records with chosen method', (t) async {
    final r = await pumpManager(t);
    await openRound(t, '৩য়');
    await tapAndSettle(t, find.text('রহিম-২'));
    await tapAndSettle(t, find.text('রহিম-১'));
    await tapAndSettle(t, find.text('kisti.recordN ২'));

    expect(find.text('kisti.sheet.bulk ২'), findsOneWidget);
    expect(find.text('kisti.detail.txn'), findsNothing, reason: 'bulk sheet has no txn/note');
    await tapAndSettle(t, find.text('kisti.method.bkash'));
    await tapAndSettle(t, find.text('kisti.form.save'));

    final calls = r.callsOf('record_payments_bulk');
    expect(calls, hasLength(1));
    expect(calls.single['p_round'], 'r3');
    expect(calls.single['p_shares'], ['r0', 'r1'], reason: 'list order, not tap order');
    expect(calls.single['p_method'], 'bkash');
    expect(find.text('kisti.recordN ২'), findsNothing, reason: 'selection cleared');
    await flushToast(t);
  });

  testWidgets('bulk toast shows the server count, not the selection size', (t) async {
    final r = kistiRemote()..bulkCount = 2;
    await pumpManager(t, remote: r);
    await openRound(t, '৩য়');
    await tapAndSettle(t, find.text('kisti.selectAll'));
    await tapAndSettle(t, find.text('kisti.recordN ৩'));
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(r.callsOf('record_payments_bulk').single['p_shares'], ['mine0', 'r0', 'r1']);
    expect(r.callsOf('record_payments_bulk').single['p_method'], 'cash', reason: 'cash is the default');
    expect(find.text('kisti.bulkDone ২'), findsOneWidget);
    await flushToast(t);
  });

  testWidgets('clear selection removes every tick', (t) async {
    await pumpManager(t);
    await openRound(t, '৩য়');
    await tapAndSettle(t, find.text('kisti.selectAll'));
    expect(find.text('kisti.recordN ৩'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.clearSelection'));
    expect(textHas('kisti.recordN'), findsNothing);
  });

  testWidgets('member select-all ticks all of that member\'s unpaid shares', (t) async {
    final r = await pumpManager(t);
    await openRound(t, '৩য়');
    // Only রহিম has more than one name, so only one "all" tick.
    expect(find.text('kisti.selectMember'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.selectMember'));
    expect(find.text('kisti.recordN ২'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.recordN ২'));
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(r.callsOf('record_payments_bulk').single['p_shares'], ['r0', 'r1']);
    await flushToast(t);
  });

  testWidgets('member select-all sits on the first due name when the first name is paid', (t) async {
    final r = kistiRemote()
      ..status['r3'] = [
        kistiStatus('r0', 'রহিম-১', 'r', true),
        kistiStatus('r1', 'রহিম-২', 'r', false),
        kistiStatus('r2', 'রহিম-৩', 'r', false),
        kistiStatus('mine0', 'করিম-১', 'mine', false),
      ];
    await pumpManager(t, remote: r);
    await openRound(t, '৩য়');
    expect(find.text('kisti.selectMember'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('r1')), matching: find.text('kisti.selectMember')),
      findsOneWidget,
      reason: 'on রহিম-২, the first due name',
    );
    await tapAndSettle(t, find.text('kisti.selectMember'));
    await tapAndSettle(t, find.text('kisti.recordN ২'));
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(r.callsOf('record_payments_bulk').single['p_shares'], ['r1', 'r2']);
    await flushToast(t);
  });

  testWidgets('plus opens the full sheet and records with txn and note', (t) async {
    final r = await pumpManager(t);
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-add-r1')));
    expect(find.text('kisti.sheet.record রহিম-২'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.method.nagad'));
    await t.enterText(find.byKey(const ValueKey('kisti-txn')), 'TX9');
    await t.enterText(find.byKey(const ValueKey('kisti-note')), 'দোকানে');
    await tapAndSettle(t, find.text('kisti.form.save'));

    final call = r.callsOf('record_payment').single;
    expect(call['p_round'], 'r2');
    expect(call['p_share'], 'r1');
    expect(call['p_method'], 'nagad');
    expect(call['p_txn'], 'TX9');
    expect(call['p_note'], 'দোকানে');
    final now = DateTime.now().toUtc().add(const Duration(hours: 6));
    final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    expect(call['p_paid_on'], today, reason: 'date starts at Dhaka today');
  });

  testWidgets('the date picker stops at today', (t) async {
    await pumpManager(t);
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-add-r1')));
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-date')));
    final cal = t.widget<CalendarSheet>(find.byType(CalendarSheet));
    final now = DateTime.now().toUtc().add(const Duration(hours: 6));
    expect(cal.last, DateTime(now.year, now.month, now.day));
    expect(cal.initial, cal.last, reason: 'starts at today');
  });

  testWidgets('blank txn is sent as null', (t) async {
    final r = await pumpManager(t);
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-add-r1')));
    await t.enterText(find.byKey(const ValueKey('kisti-txn')), '   ');
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(r.callsOf('record_payment').single['p_txn'], isNull);
    expect(r.callsOf('record_payment').single['p_note'], isNull);
  });

  testWidgets('edit opens with the existing values and updates', (t) async {
    final r = kistiRemote()
      ..priv = {
        'r2': [
          {'id': 'p2', 'share_id': 'mine0', 'txn_id': 'TX42', 'note': null},
        ],
      };
    await pumpManager(t, remote: r);
    await tapAndSettle(t, find.text('করিম-১'));
    await tapAndSettle(t, find.text('kisti.edit'));
    expect(find.text('TX42'), findsOneWidget, reason: 'txn prefilled');
    await tapAndSettle(t, find.text('kisti.method.rocket'));
    await tapAndSettle(t, find.text('kisti.form.save'));
    final call = r.callsOf('update_payment').single;
    expect(call['p_payment'], 'p2');
    expect(call['p_paid_on'], '2027-01-04');
    expect(call['p_method'], 'rocket');
    expect(call['p_txn'], 'TX42');
  });

  testWidgets('detail sheet hides edit/delete when the round is drawn', (t) async {
    final r = kistiRemote()
      ..pub['r1'] = [
        {'id': 'p9', 'share_id': 'mine0', 'paid_on': '2026-12-01', 'method': 'cash'},
      ];
    await pumpManager(t, remote: r);
    await tapAndSettle(t, find.text('করিম-১'));
    expect(find.text('kisti.edit'), findsOneWidget, reason: 'not drawn: manager can edit');
    expect(find.text('kisti.delete'), findsOneWidget);
    Navigator.of(t.element(find.text('kisti.detail.title'))).pop();
    await t.pumpAndSettle();

    await openRound(t, '১ম');
    await tapAndSettle(t, find.text('করিম-১'));
    expect(find.text('kisti.detail.title'), findsOneWidget);
    expect(find.text('kisti.edit'), findsNothing);
    expect(find.text('kisti.delete'), findsNothing);
  });

  testWidgets('delete asks for confirmation; cancel does not call delete', (t) async {
    final r = await pumpManager(t);
    await tapAndSettle(t, find.text('করিম-১'));
    await tapAndSettle(t, find.text('kisti.delete'));
    expect(find.text('kisti.deleteTitle করিম-১'), findsOneWidget);
    expect(find.text('kisti.deleteBody'), findsOneWidget);
    await tapAndSettle(t, find.text('common.cancel'));
    expect(r.callsOf('delete_payment'), isEmpty);

    await tapAndSettle(t, find.text('করিম-১'));
    await tapAndSettle(t, find.text('kisti.delete'));
    await tapAndSettle(t, find.text('kisti.delete'));
    expect(r.callsOf('delete_payment').single, {'p_payment': 'p2'});
  });

  testWidgets('record button busy-locks', (t) async {
    final r = kistiRemote()..gate = Completer<void>();
    await pumpManager(t, remote: r);
    await tapAndSettle(t, find.text('রহিম-২'));
    // Two quick taps open one sheet.
    await t.tap(find.text('kisti.recordN ১'));
    await t.tap(find.text('kisti.recordN ১'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.text('kisti.sheet.bulk ১'), findsOneWidget);
    // Two quick taps on save send once.
    await t.tap(find.text('kisti.form.save'));
    await t.tap(find.text('kisti.form.save'), warnIfMissed: false);
    await t.pump();
    // While the server answers, the bar's button stays locked.
    // (The loader spins, so pump a fixed time instead of settling.)
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.byType(FilledButton).last, warnIfMissed: false);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('kisti.sheet.bulk ১'), findsNothing);
    expect(r.callsOf('record_payments_bulk'), hasLength(1));
    r.gate!.complete();
    await t.pumpAndSettle();
    expect(r.callsOf('record_payments_bulk'), hasLength(1));
    await flushToast(t);
  });

  testWidgets('server hint ALREADY_PAID shows its translated message', (t) async {
    final r = kistiRemote()..rpcError = const PostgrestException(message: 'x', hint: 'ALREADY_PAID');
    await pumpManager(t, remote: r);
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-add-r1')));
    await tapAndSettle(t, find.text('kisti.form.save'));
    expect(find.text('errors.hint.ALREADY_PAID'), findsOneWidget);
    await flushToast(t);
  });

  testWidgets('blocked committee shows no manager actions', (t) async {
    await pumpManager(t, c: committee(blocked: true));
    expect(find.text('kisti.selectAll'), findsNothing);
    expect(find.byKey(const ValueKey('kisti-add-r1')), findsNothing);
    await tapAndSettle(t, find.text('রহিম-২'));
    expect(textHas('kisti.recordN'), findsNothing);
    await tapAndSettle(t, find.text('করিম-১'));
    expect(find.text('kisti.detail.title'), findsOneWidget);
    expect(find.text('kisti.edit'), findsNothing);
  });

  testWidgets('a refresh that draws the current round keeps it selected', (t) async {
    final repo = kistiCommitteeRepo(myRole: 'manager');
    final r = await pumpKisti(t, myRole: 'manager', repo: repo);
    expect(r.asked.last, 'r2');
    when(() => repo.rounds('c1')).thenAnswer((_) async => [
          for (final x in kistiRounds)
            RoundLite(
              id: x.id,
              number: x.number,
              scheduledDate: x.scheduledDate,
              status: x.id == 'r3' ? 'upcoming' : 'drawn',
              pot: x.pot,
            ),
        ]);
    ProviderScope.containerOf(t.element(find.byType(KistiTab))).invalidate(roundsProvider('c1'));
    await t.pumpAndSettle();
    expect(find.text('kisti.drawnLocked'), findsOneWidget, reason: 'still on round 2, now drawn');
    expect(r.asked.where((x) => x == 'r3'), isEmpty);
  });
}
