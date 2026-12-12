import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/create_committee_screen.dart';
import 'package:draw_manager/features/committees/invite_screen.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/draw/draw_logic.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class FakeRepo extends Mock implements CommitteeRepository {}

// No EasyLocalization here: tr() returns the key, digits are Bangla.
DateTime get today => dhakaToday(DateTime.now().toUtc());

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
}

Future<void> pumpScreen(WidgetTester t, FakeRepo repo, Widget screen) async {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(initialLocation: '/x', routes: [
    GoRoute(path: '/x', builder: (_, _) => screen),
    GoRoute(path: '/c/:id', builder: (_, s) => Scaffold(body: Text('SHELL ${s.pathParameters['id']}'))),
    GoRoute(path: '/c/:id/invite', builder: (_, s) => Scaffold(body: Text('INVITE ${s.pathParameters['id']}'))),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      committeeRepositoryProvider.overrideWithValue(repo),
      myProfileProvider.overrideWithValue(const MyProfile(
          id: 'u-me', fullName: 'করিম', phone: '', emailVerified: false, mustChangePassword: false, isBlocked: false)),
    ],
    child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
  ));
  await t.pumpAndSettle();
}

Committee committee(DateTime firstDraw, {KistiMode mode = KistiMode.perDraw}) => Committee(
      id: 'c1',
      name: 'দৈনিক',
      installment: 100,
      cadence: Cadence.everyNDays,
      cadenceValue: 7,
      firstDrawDate: firstDraw,
      unpaidRule: UnpaidRule.exclude,
      joinCode: 'DRW-4K7P',
      status: CommitteeStatus.setup,
      isBlocked: false,
      managerId: 'u-me',
      kistiMode: mode,
      drawAmount: mode == KistiMode.daily ? 50000 : null,
    );

FakeRepo startRepo(DateTime firstDraw) {
  final repo = FakeRepo();
  when(() => repo.committee('c1')).thenAnswer((_) async => committee(firstDraw));
  when(() => repo.members('c1')).thenAnswer((_) async => [
        const Member(
            id: 'm1',
            userId: 'u-me',
            displayName: 'করিম',
            role: 'manager',
            status: MemberStatus.approved,
            shares: [Share(id: 's1', memberId: 'm1', label: 'করিম-১')]),
      ]);
  when(() => repo.rounds('c1')).thenAnswer((_) async => const []);
  when(() => repo.myCommittees()).thenAnswer((_) async => const []);
  when(() => repo.pendingRequestCount('c1')).thenAnswer((_) async => 0);
  when(() => repo.myMembership('c1'))
      .thenAnswer((_) async => const MyMembership(id: 'm1', role: 'manager', status: MemberStatus.approved));
  when(() => repo.startCommittee('c1', firstDraw: any(named: 'firstDraw'))).thenAnswer((_) async => 3);
  return repo;
}

FakeRepo createRepo() {
  final repo = FakeRepo();
  when(() => repo.myCommittees()).thenAnswer((_) async => const []);
  when(() => repo.createCommittee(
        name: any(named: 'name'),
        installment: any(named: 'installment'),
        cadence: any(named: 'cadence'),
        cadenceValue: any(named: 'cadenceValue'),
        firstDraw: any(named: 'firstDraw'),
        unpaidRule: any(named: 'unpaidRule'),
        kistiMode: any(named: 'kistiMode'),
        drawAmount: any(named: 'drawAmount'),
      )).thenAnswer((_) async => 'new-id');
  return repo;
}

Future<void> fillCommon(WidgetTester t, {required String installment}) async {
  final fields = find.byType(EditableText);
  await t.enterText(fields.at(0), 'দৈনিক কমিটি');
  await t.enterText(fields.at(1), installment);
}

Future<void> pickFirstDraw(WidgetTester t) async {
  await t.tap(find.text('create.pickDate'));
  await settle(t);
  await t.tap(find.byKey(CalendarSheet.dayKey(today.add(const Duration(days: 3)))));
  await t.pump();
  await t.tap(find.text('calendar.choose'));
  await settle(t);
}

void main() {
  setUpAll(() {
    registerFallbackValue(UnpaidRule.exclude);
    registerFallbackValue(Cadence.monthlyDay);
    registerFallbackValue(KistiMode.perDraw);
    registerFallbackValue(DateTime(2027));
  });

  group('create screen', () {
    testWidgets('daily option shows draw amount field and estimate', (t) async {
      await pumpScreen(t, createRepo(), const CreateCommitteeScreen());
      expect(find.text('create.installment'), findsOneWidget);
      expect(find.text('create.drawAmount'), findsNothing);

      await t.tap(find.text('create.daily'));
      await settle(t);
      expect(find.text('create.dailyInstallment'), findsOneWidget);
      expect(find.text('create.installment'), findsNothing);
      expect(find.text('create.drawAmount'), findsOneWidget);

      await fillCommon(t, installment: '১০০');
      await t.enterText(find.byType(EditableText).at(2), '৫০০০০');
      await settle(t);
      // 100 per name, 10 names = 1,000 a day, 50,000 / 1,000 = 50 days.
      expect(find.text('create.estimate'), findsOneWidget);
    });

    testWidgets('daily create sends kisti mode and draw amount', (t) async {
      final repo = createRepo();
      await pumpScreen(t, repo, const CreateCommitteeScreen());
      await t.tap(find.text('create.daily'));
      await settle(t);
      await fillCommon(t, installment: '১০০');
      await t.enterText(find.byType(EditableText).at(2), '৫০০০০');
      await t.enterText(find.byType(EditableText).at(3), '৭');
      await pickFirstDraw(t);
      await t.ensureVisible(find.text('create.submit'));
      await t.tap(find.text('create.submit'));
      await settle(t);
      verify(() => repo.createCommittee(
            name: 'দৈনিক কমিটি',
            installment: 100,
            cadence: Cadence.monthlyDay,
            cadenceValue: 7,
            firstDraw: today.add(const Duration(days: 3)),
            unpaidRule: UnpaidRule.exclude,
            kistiMode: KistiMode.daily,
            drawAmount: 50000,
          )).called(1);
      expect(find.text('INVITE new-id'), findsOneWidget);
    });

    testWidgets('daily create without a draw amount shows an error and sends nothing', (t) async {
      final repo = createRepo();
      await pumpScreen(t, repo, const CreateCommitteeScreen());
      await t.tap(find.text('create.daily'));
      await settle(t);
      await fillCommon(t, installment: '১০০');
      await t.enterText(find.byType(EditableText).at(3), '৭');
      await pickFirstDraw(t);
      await t.ensureVisible(find.text('create.submit'));
      await t.tap(find.text('create.submit'));
      await settle(t);
      expect(find.text('create.errors.drawAmount'), findsOneWidget);
      verifyNever(() => repo.createCommittee(
            name: any(named: 'name'),
            installment: any(named: 'installment'),
            cadence: any(named: 'cadence'),
            cadenceValue: any(named: 'cadenceValue'),
            firstDraw: any(named: 'firstDraw'),
            unpaidRule: any(named: 'unpaidRule'),
            kistiMode: any(named: 'kistiMode'),
            drawAmount: any(named: 'drawAmount'),
          ));
    });

    testWidgets('per draw create is unchanged', (t) async {
      final repo = createRepo();
      await pumpScreen(t, repo, const CreateCommitteeScreen());
      expect(find.text('create.drawAmount'), findsNothing);
      await fillCommon(t, installment: '৫০০০');
      await t.enterText(find.byType(EditableText).at(2), '১০');
      await pickFirstDraw(t);
      await t.ensureVisible(find.text('create.submit'));
      await t.tap(find.text('create.submit'));
      await settle(t);
      verify(() => repo.createCommittee(
            name: 'দৈনিক কমিটি',
            installment: 5000,
            cadence: Cadence.monthlyDay,
            cadenceValue: 10,
            firstDraw: today.add(const Duration(days: 3)),
            unpaidRule: UnpaidRule.exclude,
            kistiMode: KistiMode.perDraw,
            drawAmount: null,
          )).called(1);
    });
  });

  group('start confirmation', () {
    testWidgets('start with a past first draw date requires a new date', (t) async {
      final repo = startRepo(today.subtract(const Duration(days: 2)));
      await pumpScreen(t, repo, const InviteScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.invite.start'));
      await settle(t);
      expect(find.text('manager.invite.datePassed'), findsOneWidget);
      final yes = find.widgetWithText(FilledButton, 'manager.invite.startYes');
      expect(t.widget<FilledButton>(yes).onPressed, isNull);
      verifyNever(() => repo.startCommittee('c1', firstDraw: any(named: 'firstDraw')));
    });

    testWidgets('start sends the changed first draw date', (t) async {
      final repo = startRepo(today.subtract(const Duration(days: 2)));
      await pumpScreen(t, repo, const InviteScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.invite.start'));
      await settle(t);
      await t.tap(find.text('manager.invite.changeDate'));
      await settle(t);
      // The sheet opens on today, and a day before today cannot be picked.
      await t.tap(find.byKey(CalendarSheet.dayKey(today.subtract(const Duration(days: 1)))));
      await t.pump();
      final newDate = today.add(const Duration(days: 4));
      await t.tap(find.byKey(CalendarSheet.dayKey(newDate)));
      await t.pump();
      await t.tap(find.text('calendar.choose'));
      await settle(t);
      expect(find.text('manager.invite.datePassed'), findsNothing);
      await t.tap(find.text('manager.invite.startYes'));
      await settle(t);
      verify(() => repo.startCommittee('c1', firstDraw: newDate)).called(1);
      expect(find.text('SHELL c1'), findsOneWidget);
    });

    testWidgets('start with a valid date sends no first draw', (t) async {
      final repo = startRepo(today.add(const Duration(days: 5)));
      await pumpScreen(t, repo, const InviteScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.invite.start'));
      await settle(t);
      expect(find.text('manager.invite.datePassed'), findsNothing);
      await t.tap(find.text('manager.invite.startYes'));
      await settle(t);
      verify(() => repo.startCommittee('c1', firstDraw: null)).called(1);
    });
  });
}
