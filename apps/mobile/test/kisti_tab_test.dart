import 'package:draw_manager/features/committees/committee_models.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'committee_shell_test.dart' show committee;
import 'kisti_test_helpers.dart';

void main() {
  setUp(loadKistiArgTemplates);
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
      for (final x in kistiRounds)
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
    final r = kistiRemote()..pub = {};
    await pumpKisti(t, remote: r);
    expect(find.text('kisti.paid'), findsNWidgets(2));
  });

  testWidgets('header counts paid/total', (t) async {
    await pumpKisti(t);
    expect(find.text('kisti.paidCount ২ ৩'), findsOneWidget);
    expect(textHas('kisti.perName ৫,০০০ ৳'), findsOneWidget);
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

  testWidgets('member sees no manager actions; a manager with the same data does', (t) async {
    for (final role in ['manager', 'member']) {
      final manager = role == 'manager';
      await pumpKisti(t, myRole: role);
      expect(find.text('kisti.selectAll'), manager ? findsOneWidget : findsNothing, reason: role);
      expect(find.byIcon(Icons.add_rounded), manager ? findsOneWidget : findsNothing, reason: role);
      await t.tap(find.text('রহিম-২'));
      await t.pumpAndSettle();
      expect(find.text('kisti.recordN ১'), manager ? findsOneWidget : findsNothing, reason: role);
      await t.tap(find.text('করিম-১'));
      await t.pumpAndSettle();
      expect(find.text('kisti.detail.title'), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), manager ? findsOneWidget : findsNothing, reason: role);
      expect(find.byIcon(Icons.delete_outline_rounded), manager ? findsOneWidget : findsNothing, reason: role);
      // A fresh tree for the next role.
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('tapping a paid row opens its details', (t) async {
    final r = kistiRemote()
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
    expect(textHas('৪ জানুয়ারি'), findsOneWidget);
  });

  testWidgets('log sheet maps actor ids to member names and shows old→new date and the method for updates', (t) async {
    final r = kistiRemote()
      ..log = [
        {
          'action': 'update', 'round_id': 'r2', 'share_id': 'r0', 'amount': 5000, //
          'paid_on': '2027-01-05', 'old_paid_on': '2027-01-06', 'method': 'bkash',
          'actor_id': 'u-gone', 'at': DateTime.now().toUtc().subtract(const Duration(hours: 2)).toIso8601String(),
        },
        {
          'action': 'update', 'round_id': 'r2', 'share_id': 'r1', 'amount': 5000, //
          'paid_on': '2027-01-05', 'old_paid_on': '2027-01-05', 'method': 'nagad',
          'actor_id': 'u-me', 'at': DateTime.now().toUtc().subtract(const Duration(hours: 3)).toIso8601String(),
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
    expect(find.text('৬ জানু → ৫ জানু · kisti.method.bkash'), findsOneWidget);
    // Only the method changed: the date is the same, so say what it is now.
    expect(find.text('রহিম-২ · kisti.roundChip ২য় · kisti.log.update ৫,০০০ ৳'), findsOneWidget);
    expect(find.text('kisti.log.methodNow kisti.method.nagad'), findsOneWidget);
    expect(find.text('৫ জানু → ৫ জানু'), findsNothing);
    expect(find.text('kisti.log.manager · ২ ঘণ্টা আগে'), findsOneWidget);
    expect(find.text('করিম-১ · kisti.roundChip ২য় · kisti.log.insert ৫,০০০ ৳'), findsOneWidget);
    expect(find.text('করিম · ১ দিন আগে'), findsOneWidget);
    // "this round" first: the 1st round's delete is hidden until "all".
    expect(textHas('kisti.log.delete'), findsNothing);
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
