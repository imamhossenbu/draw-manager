import 'package:draw_manager/core/fmt.dart';
import 'package:draw_manager/core/palette.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/kisti/daily_kisti_view.dart';
import 'package:draw_manager/features/kisti/kisti_tab.dart' show defaultRound;
import 'package:draw_manager/features/kisti/share_days_sheet.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'committee_shell_test.dart' show committee;
import 'kisti_actions_test.dart' show flushToast, tapAndSettle;
import 'kisti_test_helpers.dart';

/// Started 1 Dec 2026 (Dhaka); round 1 (drawn) on 10 Dec, round 2 on 20 Dec, round 3 on 30 Dec.
Committee dailyCommittee({bool blocked = false}) => Committee(
  id: 'c1',
  name: 'দৈনিক',
  installment: 100,
  cadence: Cadence.everyNDays,
  cadenceValue: 10,
  firstDrawDate: DateTime(2026, 12, 10),
  unpaidRule: UnpaidRule.exclude,
  joinCode: 'DRW-4K7P',
  status: CommitteeStatus.running,
  isBlocked: blocked,
  managerId: 'u-me',
  // 20:00 UTC on 30 Nov is 1 Dec in Dhaka.
  startedAt: DateTime.utc(2026, 11, 30, 20),
  kistiMode: KistiMode.daily,
  drawAmount: 3000,
);

final dailyRounds = [
  RoundLite(id: 'r1', number: 1, scheduledDate: DateTime(2026, 12, 10), status: 'drawn', pot: 3000),
  RoundLite(id: 'r2', number: 2, scheduledDate: DateTime(2026, 12, 20), status: 'upcoming', pot: 3000),
  RoundLite(id: 'r3', number: 3, scheduledDate: DateTime(2026, 12, 30), status: 'upcoming', pot: 3000),
];

/// 18:30 UTC on 14 Dec is already 00:30 on 15 Dec in Dhaka.
DateTime nearMidnight() => DateTime.utc(2026, 12, 14, 18, 30);

String _d(int day) => '2026-12-${day.toString().padLeft(2, '0')}';

/// Round 2 (11–20 Dec): রহিম-১ paid 11–15, করিম-১ paid 11–14, রহিম-২ nothing.
FakeKistiRemote dailyRemote() {
  final r0 = [for (var d = 11; d <= 15; d++) _d(d)];
  final mine = [for (var d = 11; d <= 14; d++) _d(d)];
  var n = 0;
  Map<String, dynamic> pay(String share, String day) => {
    'id': 'p${n++}',
    'share_id': share,
    'paid_on': day,
    'method': 'cash',
    'for_date': day,
  };
  final status = [
    kistiStatus('r0', 'রহিম-১', 'r', false),
    kistiStatus('r1', 'রহিম-২', 'r', false),
    kistiStatus('mine0', 'করিম-১', 'mine', false),
  ];
  return FakeKistiRemote()
    ..status = {'r1': status, 'r2': status, 'r3': status}
    ..pub = {
      'r2': [for (final d in r0) pay('r0', d), for (final d in mine) pay('mine0', d)],
    }
    ..dayRows = {
      'r0': [
        for (final d in r0) {'for_date': d},
      ],
      'mine0': [
        for (final d in mine) {'for_date': d},
      ],
    };
}

Future<FakeKistiRemote> pumpDaily(WidgetTester t, {String myRole = 'member', FakeKistiRemote? remote, Committee? c}) {
  final repo = kistiCommitteeRepo(myRole: myRole, rounds: dailyRounds);
  final com = c ?? dailyCommittee();
  when(() => repo.committee('c1')).thenAnswer((_) async => com);
  return pumpKisti(t, c: com, myRole: myRole, remote: remote ?? dailyRemote(), repo: repo, clock: nearMidnight);
}

String dayLabel(int day) => dateLong(DateTime(2026, 12, day), bangla: true);

Finder get _prev => find.byKey(const ValueKey('daily-prev'));
Finder get _next => find.byKey(const ValueKey('daily-next'));

AppPalette _palette(WidgetTester t) => t.element(find.byType(DailyKistiView)).palette;

Color? _dayColor(WidgetTester t, int day) => t
    .widget<Text>(
      find.descendant(of: find.byKey(ShareDaysSheet.dayKey(DateTime(2026, 12, day))), matching: find.byType(Text)),
    )
    .style
    ?.color;

void main() {
  setUp(loadKistiArgTemplates);
  tearDown(() => Localization.load(const Locale('bn')));

  testWidgets('daily tab shows day picker defaulting to Dhaka today', (t) async {
    await pumpDaily(t);
    expect(find.byType(DailyKistiView), findsOneWidget);
    expect(find.text(dayLabel(15)), findsOneWidget, reason: '00:30 in Dhaka is already the 15th');
    expect(find.text('kisti.daily.dayPaid ১ ৩'), findsOneWidget);
    expect(find.text('kisti.daily.roundTotal ৯ ৩০'), findsOneWidget);

    // A round whose period has not come yet (21–30 Dec) opens on its first day.
    await tapAndSettle(t, find.text('kisti.roundChip ৩য়'));
    expect(find.text(dayLabel(21)), findsOneWidget);
    // A past round (1–10 Dec) opens on its last day.
    await tapAndSettle(t, find.text('kisti.roundChip ১ম'));
    expect(find.text(dayLabel(10)), findsOneWidget);
  });

  group('defaultRound', () {
    final late = [
      RoundLite(id: 'r1', number: 1, scheduledDate: DateTime(2026, 12, 10), status: 'drawn', pot: 3000),
      // its date (20 Dec) has passed but it is not drawn yet
      RoundLite(id: 'r2', number: 2, scheduledDate: DateTime(2026, 12, 20), status: 'upcoming', pot: 3000),
      RoundLite(id: 'r3', number: 3, scheduledDate: DateTime(2026, 12, 30), status: 'upcoming', pot: 3000),
    ];

    test('daily: the round whose period holds today, even when an earlier one is still undrawn', () {
      expect(defaultRound(late, committee: dailyCommittee(), today: DateTime(2026, 12, 22))!.id, 'r3');
      expect(defaultRound(late, committee: dailyCommittee(), today: DateTime(2026, 12, 20))!.id, 'r2');
      expect(defaultRound(late, committee: dailyCommittee(), today: DateTime(2026, 12, 11))!.id, 'r2');
    });

    test('daily: no period holds today -> the first undrawn round', () {
      expect(defaultRound(late, committee: dailyCommittee(), today: DateTime(2027, 1, 5))!.id, 'r2');
      expect(defaultRound(late, committee: dailyCommittee(), today: DateTime(2026, 11, 20))!.id, 'r2');
    });

    test('per_draw and no today: the first undrawn round as before', () {
      expect(defaultRound(late, committee: committee(), today: DateTime(2026, 12, 22))!.id, 'r2');
      expect(defaultRound(late)!.id, 'r2');
    });
  });

  testWidgets('late draw: the tab opens on the round that holds today, on today', (t) async {
    final late = [
      RoundLite(id: 'r1', number: 1, scheduledDate: DateTime(2026, 12, 10), status: 'drawn', pot: 3000),
      RoundLite(id: 'r2', number: 2, scheduledDate: DateTime(2026, 12, 20), status: 'upcoming', pot: 3000),
      RoundLite(id: 'r3', number: 3, scheduledDate: DateTime(2026, 12, 30), status: 'upcoming', pot: 3000),
    ];
    final repo = kistiCommitteeRepo(rounds: late);
    when(() => repo.committee('c1')).thenAnswer((_) async => dailyCommittee());
    await pumpKisti(
      t,
      c: dailyCommittee(),
      remote: dailyRemote(),
      repo: repo,
      clock: () => DateTime.utc(2026, 12, 22, 6),
    );
    expect(find.text(dayLabel(22)), findsOneWidget, reason: '22 Dec is in round 3 (21–30 Dec), not round 2');
  });

  testWidgets('cannot step before period start or after its end', (t) async {
    await pumpDaily(t);
    for (var i = 0; i < 5; i++) {
      await tapAndSettle(t, _next);
    }
    expect(find.text(dayLabel(20)), findsOneWidget);
    await tapAndSettle(t, _next);
    expect(find.text(dayLabel(20)), findsOneWidget, reason: 'the draw day is the last one');

    for (var i = 0; i < 9; i++) {
      await tapAndSettle(t, _prev);
    }
    expect(find.text(dayLabel(11)), findsOneWidget);
    await tapAndSettle(t, _prev);
    expect(find.text(dayLabel(11)), findsOneWidget, reason: 'the day after the 1st draw is the first one');

    // "Today" jumps back.
    await tapAndSettle(t, find.byKey(const ValueKey('daily-today')));
    expect(find.text(dayLabel(15)), findsOneWidget);
  });

  testWidgets('row shows paid days out of period days', (t) async {
    await pumpDaily(t);
    expect(find.text('kisti.daily.days ৫ ১০'), findsOneWidget);
    expect(find.text('kisti.daily.days ৪ ১০'), findsOneWidget);
    expect(find.text('kisti.daily.days ০ ১০'), findsOneWidget);
    // On the 15th only রহিম-১ has paid.
    expect(textHas('kisti.paid'), findsOneWidget);
    expect(find.text('kisti.due'), findsNWidgets(2));
  });

  testWidgets('bulk ticks for the chosen day call recordDayBulk with that day', (t) async {
    final r = await pumpDaily(t, myRole: 'manager');
    await tapAndSettle(t, _next);
    expect(find.text(dayLabel(16)), findsOneWidget);
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-tick-r0')));
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-tick-r1')));
    await tapAndSettle(t, find.text('kisti.recordN ২'));
    expect(find.text('kisti.sheet.bulk ২'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.form.save'));

    final calls = r.callsOf('record_day_bulk');
    expect(calls, hasLength(1));
    expect(calls.single['p_committee'], 'c1');
    expect(calls.single['p_day'], '2026-12-16');
    expect(calls.single['p_shares'], ['r0', 'r1']);
    expect(r.callsOf('record_payments_bulk'), isEmpty);
    expect(find.text('kisti.bulkDone ২'), findsOneWidget);
    await flushToast(t);
  });

  testWidgets('share sheet range records the selected days and toasts skipped ones', (t) async {
    final r = dailyRemote()..daysCount = 2;
    await pumpDaily(t, myRole: 'manager', remote: r);
    await tapAndSettle(t, find.text('রহিম-১'));
    expect(find.byType(ShareDaysSheet), findsOneWidget);
    // Range picked backwards: 17 then 14.
    await tapAndSettle(t, find.byKey(ShareDaysSheet.dayKey(DateTime(2026, 12, 17))));
    await tapAndSettle(t, find.byKey(ShareDaysSheet.dayKey(DateTime(2026, 12, 14))));
    await tapAndSettle(t, find.text('kisti.daily.recordRange ৪'));
    expect(find.text('kisti.daily.rangeSheet রহিম-১ ৪'), findsOneWidget);
    await tapAndSettle(t, find.text('kisti.method.bkash'));
    final reads = r.asked.length;
    await tapAndSettle(t, find.text('kisti.form.save'));

    expect(r.asked.length, greaterThan(reads), reason: 'the day list behind reads again');
    final call = r.callsOf('record_payment_days').single;
    expect(call['p_share'], 'r0');
    expect(call['p_from'], '2026-12-14');
    expect(call['p_to'], '2026-12-17');
    expect(call['p_method'], 'bkash');
    expect(call['p_paid_on'], '2026-12-15', reason: 'Dhaka today');
    expect(find.text('kisti.daily.recordedSkipped ২ ২'), findsOneWidget);
    await flushToast(t);
  });

  testWidgets('member sees calendar read-only', (t) async {
    final r = await pumpDaily(t);
    await tapAndSettle(t, find.text('রহিম-১'));
    expect(find.byType(ShareDaysSheet), findsOneWidget);
    final p = _palette(t);
    expect(_dayColor(t, 12), p.primary, reason: 'paid');
    expect(_dayColor(t, 15), p.primary, reason: 'paid today');
    expect(_dayColor(t, 18), p.muted, reason: 'future');
    // রহিম-২ paid nothing: past days are due.
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await tapAndSettle(t, find.text('রহিম-২'));
    expect(_dayColor(t, 11), p.danger);
    expect(_dayColor(t, 15), p.danger, reason: 'today, not paid');

    await tapAndSettle(t, find.byKey(ShareDaysSheet.dayKey(DateTime(2026, 12, 11))));
    await tapAndSettle(t, find.byKey(ShareDaysSheet.dayKey(DateTime(2026, 12, 13))));
    expect(textHas('kisti.daily.recordRange'), findsNothing);
    expect(r.calls, isEmpty);
  });

  testWidgets('blocked committee: manager gets no write buttons', (t) async {
    await pumpDaily(t, myRole: 'manager', c: dailyCommittee(blocked: true));
    expect(find.byKey(const ValueKey('kisti-tick-r1')), findsNothing);
    expect(find.byIcon(Icons.add_rounded), findsNothing);
    await tapAndSettle(t, find.text('রহিম-১'));
    await tapAndSettle(t, find.byKey(ShareDaysSheet.dayKey(DateTime(2026, 12, 17))));
    expect(textHas('kisti.daily.recordRange'), findsNothing);
  });

  testWidgets('per draw committee still shows the old list', (t) async {
    await pumpKisti(t, c: committee());
    expect(find.byType(DailyKistiView), findsNothing);
    expect(find.text('kisti.paidCount ২ ৩'), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-next')), findsNothing);
  });

  testWidgets('log row names the instalment day', (t) async {
    final r = dailyRemote()
      ..log = [
        {
          'action': 'insert', 'round_id': 'r2', 'share_id': 'r0', 'amount': 100, //
          'paid_on': '2026-12-14', 'for_date': '2026-12-12', 'method': 'cash',
          'actor_id': 'u-me', 'at': DateTime.now().toUtc().subtract(const Duration(hours: 1)).toIso8601String(),
        },
      ];
    await pumpDaily(t, remote: r);
    await tapAndSettle(t, find.byKey(const ValueKey('kisti-history')));
    expect(
      find.text('রহিম-১ · kisti.roundChip ২য় · kisti.daily.forDate ১২ ডিসে · kisti.log.insert ১০০ ৳'),
      findsOneWidget,
    );
  });
}
