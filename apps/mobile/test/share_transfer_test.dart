import 'dart:async';

import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/member_detail_screen.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/draw/draw_providers.dart';
import 'package:draw_manager/features/draw/draw_repository.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'committee_shell_test.dart' show committee, member;
import 'draw_test_helpers.dart' show FakeDrawRemote;
import 'manager_screens_test.dart' show FakeRepo;

List<Member> _members() => [
      member('mine', 'করিম', role: 'manager', userId: 'u-me', labels: ['করিম-১']),
      member('m2', 'সালমা', labels: ['সালমা-১', 'সালমা-২']),
      member('m3', 'অনুপ', labels: ['অনুপ-১']),
      Member(id: 'm4', userId: 'u4', displayName: 'অপেক্ষায়', role: 'member', status: MemberStatus.pending),
    ];

class PumpedDetail {
  PumpedDetail(this.t, this.repo, this.remote, this.router);
  final WidgetTester t;
  final FakeRepo repo;
  final FakeDrawRemote remote;
  final GoRouter router;
}

/// The detail screen of [memberId], pushed over a HOME page so a pop is visible.
Future<PumpedDetail> pumpDetail(
  WidgetTester t, {
  CommitteeStatus status = CommitteeStatus.running,
  bool blocked = false,
  String myRole = 'manager',
  String memberId = 'm2',
  FakeDrawRemote? remote,
  List<Member> Function()? members,
}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = FakeRepo();
  final list = members ?? _members;
  when(() => repo.committee('c1')).thenAnswer((_) async => committee(status: status, blocked: blocked));
  when(() => repo.members('c1')).thenAnswer((_) async => list());
  when(() => repo.memberContacts('c1')).thenAnswer((_) async => {});
  when(() => repo.myCommittees()).thenAnswer((_) async => const []);
  when(() => repo.myMembership('c1'))
      .thenAnswer((_) async => MyMembership(id: 'mine', role: myRole, status: MemberStatus.approved));
  remote ??= FakeDrawRemote();
  final router = GoRouter(initialLocation: '/home', routes: [
    GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(path: '/x', builder: (_, _) => MemberDetailScreen(committeeId: 'c1', memberId: memberId)),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      committeeRepositoryProvider.overrideWithValue(repo),
      drawRepositoryProvider.overrideWithValue(DrawRepository(remote)),
      myProfileProvider.overrideWithValue(const MyProfile(
          id: 'u-me', fullName: 'করিম', phone: '', emailVerified: false, mustChangePassword: false, isBlocked: false)),
    ],
    child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
  ));
  await t.pumpAndSettle();
  router.push('/x');
  await t.pumpAndSettle();
  return PumpedDetail(t, repo, remote, router);
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder get transferButtons => find.text('manager.member.transfer');

void main() {
  testWidgets('manager on a running committee sees transfer; setup shows rename/delete instead', (t) async {
    await pumpDetail(t);
    expect(transferButtons, findsNWidgets(2));
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets('setup keeps rename and delete, no transfer', (t) async {
    await pumpDetail(t, status: CommitteeStatus.setup);
    expect(transferButtons, findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
    expect(find.byIcon(Icons.edit_outlined), findsNWidgets(2));
  });

  testWidgets('finished committee still offers transfer', (t) async {
    await pumpDetail(t, status: CommitteeStatus.finished);
    expect(transferButtons, findsNWidgets(2));
  });

  testWidgets('blocked committee shows no transfer', (t) async {
    await pumpDetail(t, blocked: true);
    expect(transferButtons, findsNothing);
  });

  testWidgets('member sees no transfer', (t) async {
    await pumpDetail(t, myRole: 'member');
    expect(find.text('সালমা-১'), findsOneWidget);
    expect(transferButtons, findsNothing);
  });

  testWidgets('transfer lists other approved members only', (t) async {
    await pumpDetail(t);
    await tap(t, transferButtons.first);
    expect(find.text('manager.member.transferTitle'), findsOneWidget);
    final cards = find.byType(OptionCard);
    expect(cards, findsNWidgets(2));
    expect(find.descendant(of: cards, matching: find.text('করিম')), findsOneWidget);
    expect(find.descendant(of: cards, matching: find.text('অনুপ')), findsOneWidget);
    expect(find.descendant(of: cards, matching: find.text('সালমা')), findsNothing);
    expect(find.descendant(of: cards, matching: find.text('অপেক্ষায়')), findsNothing);
  });

  testWidgets('nobody to transfer to shows the empty state', (t) async {
    await pumpDetail(t, members: () => [member('m2', 'সালমা', labels: ['সালমা-১'])]);
    await tap(t, transferButtons);
    expect(find.text('manager.member.transferEmpty'), findsOneWidget);
    expect(find.byType(OptionCard), findsNothing);
  });

  testWidgets('confirm sends shareId and target member id', (t) async {
    final env = await pumpDetail(t);
    await tap(t, transferButtons.last);
    await tap(t, find.descendant(of: find.byType(OptionCard), matching: find.text('অনুপ')));
    expect(find.text('manager.member.transferConfirmBody'), findsOneWidget);
    expect(env.remote.callsOf('transfer_share'), isEmpty, reason: 'nothing until confirmed');
    await tap(t, find.widgetWithText(FilledButton, 'manager.member.transferConfirm'));
    expect(env.remote.callsOf('transfer_share'), [
      {'p_share': 'm21', 'p_to_member': 'm3'},
    ]);
    expect(find.text('manager.member.transferred'), findsOneWidget);
  });

  testWidgets('cancelling the confirm sends nothing', (t) async {
    final env = await pumpDetail(t);
    await tap(t, transferButtons.first);
    await tap(t, find.descendant(of: find.byType(OptionCard), matching: find.text('অনুপ')));
    await tap(t, find.text('common.cancel'));
    expect(env.remote.callsOf('transfer_share'), isEmpty);
  });

  testWidgets('SAME_MEMBER hint shows its message and the page stays', (t) async {
    final remote = FakeDrawRemote()..rpcError = const PostgrestException(message: 'x', hint: 'SAME_MEMBER');
    await pumpDetail(t, remote: remote);
    await tap(t, transferButtons.first);
    await tap(t, find.descendant(of: find.byType(OptionCard), matching: find.text('অনুপ')));
    await tap(t, find.widgetWithText(FilledButton, 'manager.member.transferConfirm'));
    expect(find.text('errors.hint.SAME_MEMBER'), findsOneWidget);
    expect(find.text('manager.member.transferred'), findsNothing);
    expect(find.text('HOME'), findsNothing);
  });

  testWidgets('goes back when the refreshed member has no names left', (t) async {
    var moved = false;
    final env = await pumpDetail(t, members: () => [
          member('mine', 'করিম', role: 'manager', userId: 'u-me', labels: ['করিম-১']),
          member('m2', 'সালমা', labels: moved ? [] : ['সালমা-১']),
        ]);
    env.remote.onTransfer = () => moved = true;
    await tap(t, transferButtons);
    await tap(t, find.descendant(of: find.byType(OptionCard), matching: find.text('করিম')));
    await tap(t, find.widgetWithText(FilledButton, 'manager.member.transferConfirm'));
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('stays when the member still has other names', (t) async {
    var moved = false;
    final env = await pumpDetail(t, members: () => [
          member('mine', 'করিম', role: 'manager', userId: 'u-me', labels: ['করিম-১']),
          member('m2', 'সালমা', labels: moved ? ['সালমা-২'] : ['সালমা-১', 'সালমা-২']),
        ]);
    env.remote.onTransfer = () => moved = true;
    await tap(t, transferButtons.first);
    await tap(t, find.descendant(of: find.byType(OptionCard), matching: find.text('করিম')));
    await tap(t, find.widgetWithText(FilledButton, 'manager.member.transferConfirm'));
    expect(find.text('HOME'), findsNothing);
    expect(find.text('সালমা-১'), findsNothing);
    expect(find.text('সালমা-২'), findsOneWidget);
  });

  testWidgets('leaving the page mid-transfer does not lock later transfers', (t) async {
    final remote = FakeDrawRemote()..gate = Completer();
    final env = await pumpDetail(t, remote: remote);
    await tap(t, transferButtons.first);
    await tap(t, find.descendant(of: find.byType(OptionCard), matching: find.text('অনুপ')));
    await tap(t, find.widgetWithText(FilledButton, 'manager.member.transferConfirm'));
    // The page closes while the server is still busy.
    env.router.pop();
    await t.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
    remote.gate!.complete();
    await t.pumpAndSettle();

    env.router.push('/x');
    await t.pumpAndSettle();
    await tap(t, transferButtons.first);
    expect(find.text('manager.member.transferTitle'), findsOneWidget, reason: 'a new transfer opens');
  });
}
