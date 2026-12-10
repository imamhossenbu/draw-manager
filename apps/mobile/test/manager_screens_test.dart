import 'dart:async';

import 'package:draw_manager/core/errors.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/add_offline_member_screen.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/committee_settings_screen.dart';
import 'package:draw_manager/features/committees/invite_screen.dart';
import 'package:draw_manager/features/committees/join_requests_screen.dart';
import 'package:draw_manager/features/committees/member_detail_screen.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class FakeRepo extends Mock implements CommitteeRepository {}

Committee committee({CommitteeStatus status = CommitteeStatus.setup}) => Committee(
      id: 'c1',
      name: 'মাসিক ৫০০০',
      installment: 5000,
      cadence: Cadence.monthlyDay,
      cadenceValue: 10,
      firstDrawDate: DateTime(2027, 1, 10),
      unpaidRule: UnpaidRule.exclude,
      joinCode: 'DRW-4K7P',
      status: status,
      isBlocked: false,
      managerId: 'u-me',
    );

Member member(String id, String name, {String role = 'member', String? userId = 'x', List<String> labels = const []}) =>
    Member(
      id: id,
      userId: userId,
      displayName: name,
      role: role,
      status: MemberStatus.approved,
      shares: [for (var i = 0; i < labels.length; i++) Share(id: '$id$i', memberId: id, label: labels[i])],
    );

JoinRequest request({String? matchId, String? matchName}) => JoinRequest(
      memberId: 'r1',
      userId: 'u-new',
      displayName: 'রহিম উদ্দিন',
      phone: '+8801812990011',
      requestedAt: DateTime.now().subtract(const Duration(hours: 2)),
      offlineMatchId: matchId,
      offlineMatchName: matchName,
    );

FakeRepo fakeRepo({CommitteeStatus status = CommitteeStatus.setup, List<JoinRequest> requests = const []}) {
  final repo = FakeRepo();
  when(() => repo.committee('c1')).thenAnswer((_) async => committee(status: status));
  when(() => repo.members('c1')).thenAnswer((_) async => [
        member('mine', 'করিম', role: 'manager', userId: 'u-me', labels: ['করিম-১']),
        member('m2', 'সালমা', labels: ['সালমা-১', 'সালমা-২']),
      ]);
  when(() => repo.pendingJoinRequests('c1')).thenAnswer((_) async => requests);
  when(() => repo.memberContacts('c1')).thenAnswer((_) async => {'m2': '+8801611445566', 'mine': '+8801712345678'});
  when(() => repo.pendingRequestCount('c1')).thenAnswer((_) async => requests.length);
  when(() => repo.myMembership('c1'))
      .thenAnswer((_) async => const MyMembership(id: 'mine', role: 'manager', status: MemberStatus.approved));
  when(() => repo.rounds('c1')).thenAnswer((_) async => const []);
  when(() => repo.myCommittees()).thenAnswer((_) async => const []);
  when(() => repo.respondJoinRequest(any(),
      approve: any(named: 'approve'),
      shares: any(named: 'shares'),
      linkOfflineId: any(named: 'linkOfflineId'))).thenAnswer((_) async {});
  return repo;
}

Future<void> pump(WidgetTester t, FakeRepo repo, Widget screen) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final router = GoRouter(initialLocation: '/x', routes: [
    GoRoute(path: '/x', builder: (_, _) => screen),
    GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/c/:id', builder: (_, s) => Scaffold(body: Text('SHELL ${s.pathParameters['id']}'))),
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

Future<void> settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
}

// No EasyLocalization here: tr() returns the key.
void main() {
  setUpAll(() => registerFallbackValue(UnpaidRule.exclude));

  group('invite screen', () {
    testWidgets('start button tapped twice runs startCommittee once', (t) async {
      final repo = fakeRepo();
      final done = Completer<int>();
      when(() => repo.startCommittee('c1')).thenAnswer((_) => done.future);
      await pump(t, repo, const InviteScreen(committeeId: 'c1'));
      final start = find.widgetWithText(FilledButton, 'manager.invite.start');
      // Two presses in the same frame (a fast double tap): only the AppButton busy lock can stop the second.
      final press = t.widget<FilledButton>(start).onPressed!;
      press();
      press();
      await settle(t);
      // Confirm every dialog that opened.
      while (find.text('manager.invite.startYes').evaluate().isNotEmpty) {
        await t.tap(find.text('manager.invite.startYes'));
        await settle(t);
      }
      verify(() => repo.startCommittee('c1')).called(1);
      done.complete(3);
      await settle(t);
      expect(find.text('SHELL c1'), findsOneWidget);
    });

    testWidgets('start with NOT_ENOUGH_SHARES shows the hint message', (t) async {
      final repo = fakeRepo();
      when(() => repo.startCommittee('c1')).thenAnswer((_) async => throw const AppException('NOT_ENOUGH_SHARES'));
      await pump(t, repo, const InviteScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.invite.start'));
      await settle(t);
      await t.tap(find.text('manager.invite.startYes'));
      await settle(t);
      expect(find.text('errors.hint.NOT_ENOUGH_SHARES'), findsOneWidget);
      expect(find.text('SHELL c1'), findsNothing);
    });

    testWidgets('regenerate asks for confirmation first', (t) async {
      final repo = fakeRepo();
      when(() => repo.regenerateJoinCode('c1')).thenAnswer((_) async => 'DRW-NEW1');
      await pump(t, repo, const InviteScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.invite.regenerate'));
      await settle(t);
      verifyNever(() => repo.regenerateJoinCode('c1'));
      await t.tap(find.text('common.cancel'));
      await settle(t);
      verifyNever(() => repo.regenerateJoinCode('c1'));
      await t.tap(find.text('manager.invite.regenerate'));
      await settle(t);
      await t.tap(find.text('manager.invite.regenerateYes'));
      await settle(t);
      verify(() => repo.regenerateJoinCode('c1')).called(1);
    });

    testWidgets('running committee: no start button', (t) async {
      await pump(t, fakeRepo(status: CommitteeStatus.running), const InviteScreen(committeeId: 'c1'));
      expect(find.text('DRW-4K7P'), findsOneWidget);
      expect(find.text('manager.invite.start'), findsNothing);
    });
  });

  group('join requests', () {
    testWidgets('offline match: link option, stepper hidden when linked, shares 0 sent', (t) async {
      final repo = fakeRepo(requests: [request(matchId: 'o1', matchName: 'রহিম')]);
      await pump(t, repo, const JoinRequestsScreen(committeeId: 'c1'));
      expect(find.text('manager.requests.link'), findsOneWidget);
      expect(find.byType(CountStepper), findsNothing);
      expect(find.text('manager.requests.keepsOld'), findsOneWidget);
      await t.tap(find.text('manager.requests.approve'));
      await settle(t);
      verify(() => repo.respondJoinRequest('r1', approve: true, shares: 0, linkOfflineId: 'o1')).called(1);
    });

    testWidgets('unticking the link brings the stepper back and sends the chosen count', (t) async {
      final repo = fakeRepo(requests: [request(matchId: 'o1', matchName: 'রহিম')]);
      await pump(t, repo, const JoinRequestsScreen(committeeId: 'c1'));
      await t.tap(find.byType(ToggleRow));
      await settle(t);
      expect(find.byType(CountStepper), findsOneWidget);
      await t.tap(find.byIcon(Icons.add));
      await settle(t);
      await t.tap(find.text('manager.requests.approve'));
      await settle(t);
      verify(() => repo.respondJoinRequest('r1', approve: true, shares: 2)).called(1);
    });

    testWidgets('no offline match: no link option', (t) async {
      await pump(t, fakeRepo(requests: [request()]), const JoinRequestsScreen(committeeId: 'c1'));
      expect(find.text('manager.requests.link'), findsNothing);
      expect(find.byType(CountStepper), findsOneWidget);
    });

    testWidgets('share stepper never goes below 1', (t) async {
      await pump(t, fakeRepo(requests: [request()]), const JoinRequestsScreen(committeeId: 'c1'));
      expect(find.text('১'), findsOneWidget);
      await t.tap(find.byIcon(Icons.remove));
      await settle(t);
      expect(find.text('১'), findsOneWidget);
      await t.tap(find.byIcon(Icons.add));
      await settle(t);
      expect(find.text('২'), findsOneWidget);
      await t.tap(find.byIcon(Icons.remove));
      await t.tap(find.byIcon(Icons.remove), warnIfMissed: false);
      await settle(t);
      expect(find.text('১'), findsOneWidget);
    });

    testWidgets('running committee: no stepper, explanation shown, 0 shares sent', (t) async {
      final repo = fakeRepo(status: CommitteeStatus.running, requests: [request()]);
      await pump(t, repo, const JoinRequestsScreen(committeeId: 'c1'));
      expect(find.byType(CountStepper), findsNothing);
      expect(find.text('manager.requests.runningNote'), findsOneWidget);
      await t.tap(find.text('manager.requests.approve'));
      await settle(t);
      verify(() => repo.respondJoinRequest('r1', approve: true, shares: 0)).called(1);
    });

    testWidgets('reject sends approve false', (t) async {
      final repo = fakeRepo(requests: [request()]);
      await pump(t, repo, const JoinRequestsScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.requests.reject'));
      await settle(t);
      verify(() => repo.respondJoinRequest('r1', approve: false, shares: 0)).called(1);
    });
  });

  group('member detail', () {
    testWidgets('setup: can remove names and the member', (t) async {
      await pump(t, fakeRepo(), const MemberDetailScreen(committeeId: 'c1', memberId: 'm2'));
      expect(find.text('সালমা-২'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      expect(find.text('manager.member.removeMember'), findsOneWidget);
      expect(find.text('manager.member.call'), findsOneWidget);
    });

    testWidgets('running committee: member detail hides remove-share/remove-member, keeps rename', (t) async {
      await pump(t, fakeRepo(status: CommitteeStatus.running), const MemberDetailScreen(committeeId: 'c1', memberId: 'm2'));
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.text('manager.member.removeMember'), findsNothing);
      expect(find.text('manager.member.addName'), findsNothing);
      expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
    });

    testWidgets('the manager cannot be removed', (t) async {
      await pump(t, fakeRepo(), const MemberDetailScreen(committeeId: 'c1', memberId: 'mine'));
      expect(find.text('manager.member.removeMember'), findsNothing);
    });

    testWidgets('own detail shows the phone but no call button', (t) async {
      await pump(t, fakeRepo(), const MemberDetailScreen(committeeId: 'c1', memberId: 'mine'));
      expect(find.textContaining(RegExp(r'01712-345678|০১৭১২-৩৪৫৬৭৮')), findsOneWidget);
      expect(find.text('manager.member.call'), findsNothing);
      expect(find.text('manager.member.noPhone'), findsNothing);
    });

    testWidgets('rename calls the repository with the new label', (t) async {
      final repo = fakeRepo();
      when(() => repo.renameShare(any(), any())).thenAnswer((_) async {});
      await pump(t, repo, const MemberDetailScreen(committeeId: 'c1', memberId: 'm2'));
      await t.tap(find.byIcon(Icons.edit_outlined).first);
      await settle(t);
      await t.enterText(find.byType(TextField), 'সালমা বড়');
      await t.tap(find.text('common.save'));
      await settle(t);
      verify(() => repo.renameShare('m20', 'সালমা বড়')).called(1);
    });
  });

  group('settings', () {
    testWidgets('delete committee only offered in setup', (t) async {
      await pump(t, fakeRepo(), const CommitteeSettingsScreen(committeeId: 'c1'));
      expect(find.text('manager.settings.delete'), findsOneWidget);
    });

    testWidgets('running: no delete', (t) async {
      await pump(t, fakeRepo(status: CommitteeStatus.running), const CommitteeSettingsScreen(committeeId: 'c1'));
      expect(find.text('manager.settings.delete'), findsNothing);
    });

    testWidgets('delete needs two confirmations', (t) async {
      final repo = fakeRepo();
      when(() => repo.deleteCommittee('c1')).thenAnswer((_) async {});
      await pump(t, repo, const CommitteeSettingsScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.settings.delete'));
      await settle(t);
      await t.tap(find.text('manager.settings.deleteYes'));
      await settle(t);
      verifyNever(() => repo.deleteCommittee('c1'));
      await t.tap(find.text('manager.settings.deleteFinal'));
      await settle(t);
      verify(() => repo.deleteCommittee('c1')).called(1);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('save sends the trimmed-name call with the chosen rule', (t) async {
      final repo = fakeRepo();
      when(() => repo.updateCommittee(any(), name: any(named: 'name'), unpaidRule: any(named: 'unpaidRule')))
          .thenAnswer((_) async {});
      await pump(t, repo, const CommitteeSettingsScreen(committeeId: 'c1'));
      await t.enterText(find.byType(TextFormField), 'নতুন নাম');
      await t.tap(find.text('create.warn'));
      await settle(t);
      await t.tap(find.text('common.save'));
      await settle(t);
      verify(() => repo.updateCommittee('c1', name: 'নতুন নাম', unpaidRule: UnpaidRule.warn)).called(1);
    });
  });

  group('add offline member', () {
    testWidgets('empty name is refused locally', (t) async {
      final repo = fakeRepo();
      await pump(t, repo, const AddOfflineMemberScreen(committeeId: 'c1'));
      await t.tap(find.text('manager.addOffline.submit'));
      await settle(t);
      expect(find.text('manager.addOffline.nameRequired'), findsOneWidget);
      verifyNever(() => repo.addOfflineMember(any(),
          name: any(named: 'name'), phone: any(named: 'phone'), shares: any(named: 'shares')));
    });
  });

  group('repository', () {
    test('addOfflineMember normalizes the phone; a bad phone never reaches the server', () async {
      final remote = _Remote();
      final repo = CommitteeRepository(remote);
      await repo.addOfflineMember('c1', name: ' রহিম ', phone: '০১৮১২-৯৯০০১১', shares: 2);
      expect(remote.calls.single.$1, 'add_offline_member');
      expect(remote.calls.single.$2, {'p_committee': 'c1', 'p_name': 'রহিম', 'p_phone': '+8801812990011', 'p_shares': 2});
      remote.calls.clear();
      await expectLater(
        repo.addOfflineMember('c1', name: 'রহিম', phone: '123'),
        throwsA(isA<AppException>().having((e) => e.code, 'code', 'INVALID_PHONE')),
      );
      expect(remote.calls, isEmpty);
      await repo.addOfflineMember('c1', name: 'রহিম', phone: '  ');
      expect(remote.calls.single.$2['p_phone'], isNull);
    });

    test('respondJoinRequest and memberContacts use the migration parameter names', () async {
      final remote = _Remote();
      final repo = CommitteeRepository(remote);
      await repo.respondJoinRequest('r1', approve: true, shares: 0, linkOfflineId: 'o1');
      expect(remote.calls.single.$1, 'respond_join_request');
      expect(remote.calls.single.$2, {'p_member': 'r1', 'p_approve': true, 'p_shares': 0, 'p_link_offline': 'o1'});
      remote.calls.clear();
      remote.result = [
        {'member_id': 'm1', 'phone': '+8801711111111'},
        {'member_id': 'm2', 'phone': null},
      ];
      expect(await repo.memberContacts('c1'), {'m1': '+8801711111111'});
      expect(remote.calls.single.$1, 'committee_member_contacts');
      expect(remote.calls.single.$2, {'p_committee_id': 'c1'});
    });
  });
}

class _Remote extends Fake implements CommitteeRemote {
  final calls = <(String, Map<String, dynamic>)>[];
  dynamic result = 'new-id';
  @override
  Future<dynamic> rpc(String fn, Map<String, dynamic> params) async {
    calls.add((fn, params));
    return result;
  }
}
