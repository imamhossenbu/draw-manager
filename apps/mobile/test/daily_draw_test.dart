import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/summary_tab.dart';
import 'package:draw_manager/widgets/common.dart' show AppField, CalendarSheet;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'committee_shell_test.dart' show committee;
import 'draw_test_helpers.dart';
import 'round_actions_test.dart' show dialogConfirm;

/// A daily committee: 100 ৳ a day per name, each draw pays 10,000 ৳.
Committee dailyCommittee({bool blocked = false}) => Committee(
  id: 'c1',
  name: 'দৈনিক',
  installment: 100,
  cadence: Cadence.monthlyDay,
  cadenceValue: 10,
  firstDrawDate: DateTime(2027, 1, 10),
  unpaidRule: UnpaidRule.exclude,
  joinCode: 'DRW-4K7P',
  status: CommitteeStatus.running,
  isBlocked: blocked,
  managerId: 'u-me',
  kistiMode: KistiMode.daily,
  drawAmount: 10000,
);

/// The default rounds with a 10,000 ৳ pot each.
List<Map<String, dynamic>> dailyRows() => [
  for (final r in defaultRoundRows()) {...r, 'pot': 10000},
];

Map<String, dynamic> collectedRow(int collected, {int carry = 0, int pot = 10000}) => {
  'collected': collected,
  'carry': carry,
  'pot': pot,
};

/// rd2 due today, with [collected] gathered of its 10,000 ৳.
FakeDrawRemote dailyRemote({int collected = 8500, int carry = 0}) =>
    drawRemote()..collected = {'rd2': collectedRow(collected, carry: carry), 'rd3': collectedRow(0)};

Finder spinButton() => find.ancestor(of: find.text('draw.spin'), matching: find.byType(FilledButton));

Future<void> tapAndSettle(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  setUp(loadDrawArgTemplates);
  tearDown(() => Localization.load(const Locale('bn')));

  testWidgets('daily current card shows collected over pot with carry', (t) async {
    final remote = dailyRemote(collected: 8500, carry: 300);
    await pumpDraw(t, c: dailyCommittee(), remote: remote, rounds: RoundsHolder(dailyRows()));
    expect(remote.callsOf('round_collected'), [
      {'p_round': 'rd2'},
    ]);
    expect(find.text('draw.daily.progress ৮,৫০০ ১০,০০০'), findsOneWidget);
    expect(find.text('draw.daily.carry ৩০০'), findsOneWidget);
    final bar = t.widget<FractionallySizedBox>(find.byKey(const ValueKey('daily-progress-fill')));
    expect(bar.widthFactor, closeTo(0.85, 0.001));

    // Over the target: the bar stops full, and no carry line without a carry.
    final over = dailyRemote(collected: 12000);
    await pumpDraw(t, c: dailyCommittee(), remote: over, rounds: RoundsHolder(dailyRows()));
    expect(find.text('draw.daily.progress ১২,০০০ ১০,০০০'), findsOneWidget);
    expect(textHas('draw.daily.carry'), findsNothing);
    expect(t.widget<FractionallySizedBox>(find.byKey(const ValueKey('daily-progress-fill'))).widthFactor, 1);
  });

  testWidgets('spin below target asks first; cancel sends nothing; confirm draws once', (t) async {
    final rounds = RoundsHolder(dailyRows());
    final remote = dailyRemote(collected: 8500)
      ..onDraw = () => rounds.rows = [
        rounds.rows[0],
        roundRow(
          'rd2',
          2,
          today,
          status: 'drawn',
          winner: 'r1',
          winnerMember: 'r',
          drawnAt: DateTime.now(),
          eligible: const ['mine0', 'mine1', 'r1'],
          pot: 10000,
        ),
        rounds.rows[2],
      ];
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: rounds);

    await tapAndSettle(t, spinButton());
    expect(find.text('draw.daily.shortTitle'), findsOneWidget);
    expect(find.text('draw.daily.shortBody ১,৫০০'), findsOneWidget);
    await tapAndSettle(t, find.widgetWithText(OutlinedButton, 'common.cancel'));
    expect(find.text('draw.daily.shortTitle'), findsNothing);
    expect(remote.callsOf('draw_round'), isEmpty);

    await tapAndSettle(t, spinButton());
    await t.tap(find.widgetWithText(FilledButton, 'draw.daily.shortConfirm'));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 5300));
    await t.pumpAndSettle();
    expect(remote.callsOf('draw_round'), [
      {'p_round': 'rd2'},
    ]);
    expect(find.text('draw.won রহিম-২ ১০,০০০ ৳'), findsOneWidget);
  });

  testWidgets('spin at or above target draws without asking', (t) async {
    final remote = dailyRemote(collected: 10000)..gate = null;
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: RoundsHolder(dailyRows()));
    await t.tap(spinButton());
    await t.pump();
    await t.pump();
    expect(find.text('draw.daily.shortTitle'), findsNothing);
    expect(remote.callsOf('draw_round'), [
      {'p_round': 'rd2'},
    ]);
    await t.pump(const Duration(milliseconds: 5300));
    await t.pumpAndSettle();
  });

  testWidgets('spin when what was gathered cannot be read: error toast, no draw', (t) async {
    final remote = dailyRemote(collected: 8500);
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: RoundsHolder(dailyRows()));
    remote.collectedError = Exception('offline');
    await t.tap(spinButton());
    await t.pump();
    await t.pump();
    expect(find.text('errors.generic'), findsOneWidget);
    expect(find.text('draw.daily.shortTitle'), findsNothing);
    expect(remote.callsOf('draw_round'), isEmpty);
    await t.pump(const Duration(seconds: 4));
    await t.pumpAndSettle();
  });

  testWidgets('spin reads what was gathered afresh, not the cached value', (t) async {
    final remote = dailyRemote(collected: 10000);
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: RoundsHolder(dailyRows()));
    // A payment was undone on another phone: the server now has less than the card shows.
    remote.collected['rd2'] = collectedRow(9000);
    await tapAndSettle(t, spinButton());
    expect(find.text('draw.daily.shortBody ১,০০০'), findsOneWidget);
  });

  testWidgets('excluded line shows unpaid day counts', (t) async {
    final remote = dailyRemote()
      ..previews['rd2'] = [
        pool('mine0', 'করিম-১'),
        pool('mine1', 'করিম-২'),
        pool('r1', 'রহিম-২', unpaid: true, unpaidDays: 1),
        pool('s0', 'সালমা', eligible: false, unpaid: true, unpaidDays: 2),
      ];
    await pumpDraw(t, c: dailyCommittee(), remote: remote, rounds: RoundsHolder(dailyRows()));
    expect(find.text('draw.excluded draw.daily.daysDue সালমা ২'), findsOneWidget);
    expect(find.text('draw.daily.unpaidWarn draw.daily.daysDue রহিম-২ ১'), findsOneWidget);
    expect(find.text('draw.unpaidWarn'), findsNothing);
  });

  testWidgets('manager changes a round pot; member and blocked see no button', (t) async {
    final rounds = RoundsHolder(dailyRows());
    final remote = dailyRemote();
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: rounds);
    Finder rowPot(String id, String text) =>
        find.descendant(of: find.byKey(ValueKey('row-pot-$id')), matching: find.text(text), matchRoot: true);
    expect(rowPot('rd1', 'draw.pot ১০,০০০ ৳'), findsOneWidget, reason: "each row shows its round's pot");
    expect(rowPot('rd2', 'draw.pot ১০,০০০ ৳'), findsOneWidget);
    expect(find.byKey(const ValueKey('pot-rd1')), findsNothing, reason: 'drawn rounds keep their pot');
    expect(find.byKey(const ValueKey('pot-rd2')), findsOneWidget);

    await tapAndSettle(t, find.byKey(const ValueKey('pot-rd2')));
    expect(find.text('draw.daily.potTitle'), findsOneWidget);
    final field = t.widget<AppField>(find.byType(AppField));
    expect(field.controller.text, '১০০০০', reason: 'starts from the current pot');

    // Nothing to send while the amount is not a positive number.
    await t.enterText(find.byType(TextFormField), '0');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'draw.daily.potConfirm'));
    await t.pump();
    expect(remote.callsOf('set_round_pot'), isEmpty);

    await t.enterText(find.byType(TextFormField), '১২০০০');
    await t.pump();
    // The server's answer: rd2 now pays 12,000.
    rounds.rows = [
      rounds.rows[0],
      {...rounds.rows[1], 'pot': 12000},
      rounds.rows[2],
    ];
    final before = remote.callsOf('round_collected').length;
    await t.tap(find.widgetWithText(FilledButton, 'draw.daily.potConfirm'));
    await t.pump();
    await t.pump();
    expect(remote.callsOf('set_round_pot'), [
      {'p_round': 'rd2', 'p_amount': 12000},
    ]);
    expect(find.text('draw.daily.potChanged'), findsOneWidget);
    await t.pumpAndSettle();
    expect(remote.callsOf('round_collected').length, greaterThan(before), reason: "the card reads rd2's pot again");
    expect(rowPot('rd2', 'draw.pot ১২,০০০ ৳'), findsOneWidget, reason: 'the row shows the new pot');
    expect(rowPot('rd3', 'draw.pot ১০,০০০ ৳'), findsOneWidget);

    await pumpDraw(t, c: dailyCommittee(), remote: dailyRemote(), rounds: RoundsHolder(dailyRows()));
    expect(find.byKey(const ValueKey('pot-rd3')), findsNothing, reason: 'members see no button');
    await pumpDraw(
      t,
      c: dailyCommittee(blocked: true),
      myRole: 'manager',
      remote: dailyRemote(),
      rounds: RoundsHolder(dailyRows()),
    );
    expect(find.byKey(const ValueKey('pot-rd3')), findsNothing, reason: 'blocked: no one writes');
  });

  testWidgets('daily date change says the kisti move with it', (t) async {
    final remote = dailyRemote();
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: RoundsHolder(dailyRows()));
    await tapAndSettle(t, find.byKey(const ValueKey('date-rd3')));
    final old = today.add(const Duration(days: 30));
    final pick = old.add(const Duration(days: 1));
    await tapAndSettle(t, find.byKey(CalendarSheet.dayKey(pick)));
    await tapAndSettle(t, find.text('calendar.choose'));
    expect(textHas('draw.daily.dateMovesKisti'), findsOneWidget);
  });

  testWidgets('daily date change reads the collected amounts again', (t) async {
    final remote = dailyRemote();
    await pumpDraw(t, c: dailyCommittee(), myRole: 'manager', remote: remote, rounds: RoundsHolder(dailyRows()));
    final before = remote.callsOf('round_collected').length;
    await tapAndSettle(t, find.byKey(const ValueKey('date-rd3')));
    final pick = today.add(const Duration(days: 31));
    await tapAndSettle(t, find.byKey(CalendarSheet.dayKey(pick)));
    await tapAndSettle(t, find.text('calendar.choose'));
    await tapAndSettle(t, dialogConfirm('draw.dateConfirm'));
    expect(remote.callsOf('set_round_date'), hasLength(1));
    expect(
      remote.callsOf('round_collected').length,
      greaterThan(before),
      reason: 'kisti moved between rounds, so collected changed',
    );
  });

  testWidgets('per draw draw tab unchanged (no progress bar, no pot button)', (t) async {
    final remote = drawRemote();
    final rounds = RoundsHolder(defaultRoundRows());
    await pumpDraw(t, c: committee(), myRole: 'manager', remote: remote, rounds: rounds);
    expect(remote.callsOf('round_collected'), isEmpty);
    expect(textHas('draw.daily.'), findsNothing);
    expect(find.byKey(const ValueKey('daily-progress-fill')), findsNothing);
    expect(find.byKey(const ValueKey('pot-rd3')), findsNothing);
    expect(find.byKey(const ValueKey('date-rd3')), findsOneWidget);
    expect(find.byKey(const ValueKey('row-pot-rd2')), findsNothing, reason: 'per draw rows show no pot');
    expect(find.text('draw.excluded সালমা'), findsOneWidget);

    // Spinning asks nothing.
    await t.tap(spinButton());
    await t.pump();
    await t.pump();
    expect(find.text('draw.daily.shortTitle'), findsNothing);
    expect(remote.callsOf('draw_round'), hasLength(1));
    await t.pump(const Duration(milliseconds: 5300));
    await t.pumpAndSettle();
  });

  testWidgets('summary shows daily labels and next round pot', (t) async {
    final rows = dailyRows();
    rows[2] = {...rows[2], 'pot': 12000};
    rows[1] = {...rows[1], 'pot': 9000};
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: drawOverrides(drawCommitteeRepo(RoundsHolder(rows)), dailyRemote()),
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(body: SummaryTab(committee: dailyCommittee(), isManager: false)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('summary.perDayInstallment'), findsOneWidget);
    expect(find.text('summary.perInstallment'), findsNothing);
    expect(find.text('১০০ ৳'), findsOneWidget);
    expect(find.text('৯,০০০ ৳'), findsOneWidget, reason: "the next upcoming round's own pot");
    expect(find.text('summary.potEstimate'), findsNothing);
    expect(find.text('draw.daily.progress ৮,৫০০ ১০,০০০'), findsOneWidget, reason: "rd2's collected over its pot");
  });

  testWidgets('per draw summary shows no collected line', (t) async {
    final remote = drawRemote();
    await t.pumpWidget(
      ProviderScope(
        overrides: drawOverrides(drawCommitteeRepo(RoundsHolder(defaultRoundRows())), remote),
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(body: SummaryTab(committee: committee(), isManager: false)),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('summary.perInstallment'), findsOneWidget);
    expect(textHas('draw.daily.'), findsNothing);
    expect(remote.callsOf('round_collected'), isEmpty);
  });

  test('daily setup summary: the planned draw amount, not installment × names', () {
    final setup = Committee(
      id: 'c1',
      name: 'দৈনিক',
      installment: 100,
      cadence: Cadence.monthlyDay,
      cadenceValue: 10,
      firstDrawDate: DateTime(2027, 1, 10),
      unpaidRule: UnpaidRule.exclude,
      joinCode: 'DRW-4K7P',
      status: CommitteeStatus.setup,
      isBlocked: false,
      managerId: 'u-me',
      kistiMode: KistiMode.daily,
      drawAmount: 10000,
    );
    final d = SummaryData.from(setup, drawMembers, const [], 'u-me');
    expect(d.pot, 10000);
    expect(d.potEstimated, isFalse);
  });
}
