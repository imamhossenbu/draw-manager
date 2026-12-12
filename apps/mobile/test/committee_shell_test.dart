import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/committee_shell.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/draw/draw_providers.dart';
import 'package:draw_manager/features/draw/draw_repository.dart';
import 'package:draw_manager/features/draw/draw_tab.dart';
import 'package:draw_manager/features/kisti/kisti_providers.dart';
import 'package:draw_manager/features/kisti/kisti_repository.dart';
import 'package:draw_manager/features/kisti/kisti_tab.dart';
import 'package:draw_manager/core/errors.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'draw_test_helpers.dart' show drawRemote;

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class FakeRepo extends Mock implements CommitteeRepository {}

/// No payments anywhere: every round's status is empty.
class _EmptyKistiRemote extends Fake implements KistiRemote {
  @override
  Future<List<Map<String, dynamic>>> roundStatus(String roundId) async => [];
  @override
  Future<List<Map<String, dynamic>>> publicPayments(String roundId) async => [];
  @override
  Future<List<Map<String, dynamic>>> privatePayments(String roundId) async => [];
}

SessionController fakeSession() {
  final client = MockClient();
  final auth = MockAuth();
  when(() => client.auth).thenReturn(auth);
  when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
  final s = SessionController(client);
  s.profile = const MyProfile(
      id: 'u-me', fullName: 'করিম', phone: '', emailVerified: false, mustChangePassword: false, isBlocked: false);
  return s;
}

Committee committee({bool blocked = false, CommitteeStatus status = CommitteeStatus.running}) => Committee(
      id: 'c1',
      name: 'মাসিক ৫০০০',
      installment: 5000,
      cadence: Cadence.monthlyDay,
      cadenceValue: 10,
      firstDrawDate: DateTime(2027, 1, 10),
      unpaidRule: UnpaidRule.exclude,
      joinCode: 'DRW-4K7P',
      status: status,
      isBlocked: blocked,
      managerId: 'u-me',
    );

Member member(String id, String name, {String role = 'member', String? userId = 'x', List<String> labels = const []}) => Member(
      id: id,
      userId: userId,
      displayName: name,
      role: role,
      status: MemberStatus.approved,
      shares: [for (var i = 0; i < labels.length; i++) Share(id: '$id$i', memberId: id, label: labels[i])],
    );

Future<void> pumpShell(
  WidgetTester t, {
  Committee? c,
  MemberStatus myStatus = MemberStatus.approved,
  String myRole = 'member',
  int pending = 0,
  Object? committeeError,
  int committeeFailures = 1 << 30,
  bool noMembership = false,
  Object? membershipError,
  List<Member>? members,
  List<RoundLite>? rounds,
  int initialTab = 0,
}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = FakeRepo();
  var calls = 0;
  when(() => repo.committee('c1')).thenAnswer((_) async {
    if (committeeError != null && calls++ < committeeFailures) throw committeeError;
    return c ?? committee();
  });
  when(() => repo.myMembership('c1')).thenAnswer((_) async {
    if (membershipError != null) throw membershipError;
    return noMembership ? null : MyMembership(id: 'mine', role: myRole, status: myStatus);
  });
  when(() => repo.members('c1')).thenAnswer((_) async => members ?? [
        member('mine', 'করিম', role: 'manager', userId: 'u-me', labels: ['করিম-১', 'করিম-২']),
        member('r', 'রহিম', userId: null, labels: ['রহিম']),
      ]);
  when(() => repo.rounds('c1')).thenAnswer((_) async => rounds ?? [
        RoundLite(id: 'r1', number: 1, scheduledDate: DateTime(2027, 1, 10), status: 'upcoming', pot: 60000),
      ]);
  when(() => repo.pendingRequestCount('c1')).thenAnswer((_) async => pending);
  final router = GoRouter(initialLocation: '/c/c1', routes: [
    GoRoute(path: '/home', builder: (_, _) => const Scaffold(body: Text('HOME'))),
    GoRoute(
        path: '/c/:id', builder: (_, s) => CommitteeShell(committeeId: s.pathParameters['id']!, initialTab: initialTab)),
    GoRoute(path: '/c/:id/member/:mid', builder: (_, s) => Scaffold(body: Text('MEMBER ${s.pathParameters['mid']}'))),
    GoRoute(path: '/c/:id/invite', builder: (_, _) => const Scaffold(body: Text('INVITE'))),
  ]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(fakeSession()),
      committeeRepositoryProvider.overrideWithValue(repo),
      kistiRepositoryProvider.overrideWithValue(KistiRepository(_EmptyKistiRemote())),
      drawRepositoryProvider.overrideWithValue(DrawRepository(drawRemote())),
    ],
    child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
  ));
  await t.pumpAndSettle();
}

// No EasyLocalization here: tr() returns the key.
void main() {
  testWidgets('pending member sees waiting screen, no tabs', (t) async {
    await pumpShell(t, myStatus: MemberStatus.pending);
    expect(find.text('committee.pendingWait'), findsOneWidget);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('summary.perInstallment'), findsNothing);
  });

  testWidgets('pill tabs have no divider and use on-primary label colour', (t) async {
    await pumpShell(t);
    final bar = t.widget<TabBar>(find.byType(TabBar));
    expect(bar.dividerColor, Colors.transparent);
    expect(bar.labelColor, AppPalette.dark.onPrimary);
  });

  testWidgets('kisti tab shows the instalments; draw tab shows the draws', (t) async {
    await pumpShell(t);
    expect(find.byType(Tab), findsNWidgets(4));
    await t.tap(find.text('committee.tabs.kisti'));
    await t.pumpAndSettle();
    expect(find.byType(KistiTab), findsOneWidget);
    expect(find.byType(DrawTab), findsNothing);
    await t.tap(find.text('committee.tabs.draw'));
    await t.pumpAndSettle();
    expect(find.byType(DrawTab), findsOneWidget);
  });

  testWidgets('initialTab opens that tab', (t) async {
    await pumpShell(t, initialTab: 2);
    expect(find.byType(DrawTab), findsOneWidget);
  });

  testWidgets('blocked committee shows the banner', (t) async {
    await pumpShell(t, c: committee(blocked: true));
    expect(find.text('committee.blockedBanner'), findsOneWidget);
  });

  testWidgets('unblocked committee has no banner', (t) async {
    await pumpShell(t);
    expect(find.text('committee.blockedBanner'), findsNothing);
  });

  testWidgets('manager sees requests banner with count; member does not', (t) async {
    await pumpShell(t, myRole: 'manager', pending: 2);
    await t.tap(find.text('committee.tabs.members'));
    await t.pumpAndSettle();
    expect(find.text('members.requests'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    expect(find.byIcon(Icons.person_add_alt_1_outlined), findsOneWidget);
  });

  testWidgets('plain member: no requests banner, no manager icons', (t) async {
    await pumpShell(t, myRole: 'member', pending: 2);
    await t.tap(find.text('committee.tabs.members'));
    await t.pumpAndSettle();
    expect(find.text('members.requests'), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsNothing);
  });

  testWidgets('members tab lists chips: manager, no-app and share labels', (t) async {
    await pumpShell(t, myRole: 'manager');
    await t.tap(find.text('committee.tabs.members'));
    await t.pumpAndSettle();
    expect(find.text('করিম-১'), findsOneWidget);
    expect(find.text('members.manager'), findsOneWidget);
    expect(find.text('members.noApp'), findsOneWidget);
  });

  testWidgets('manager taps a member: opens /c/<id>/member/<memberId>', (t) async {
    await pumpShell(t, myRole: 'manager');
    await t.tap(find.text('committee.tabs.members'));
    await t.pumpAndSettle();
    await t.tap(find.text('রহিম').first);
    await t.pumpAndSettle();
    expect(find.text('MEMBER r'), findsOneWidget);
  });

  testWidgets('setup committee: manager sees the invite card, tap opens invite', (t) async {
    await pumpShell(t, c: committee(status: CommitteeStatus.setup), myRole: 'manager');
    expect(find.text('summary.inviteTitle'), findsOneWidget);
    await t.tap(find.text('summary.inviteTitle'));
    await t.pumpAndSettle();
    expect(find.text('INVITE'), findsOneWidget);
  });

  testWidgets('no access: friendly state, not a crash', (t) async {
    await pumpShell(t, committeeError: const AppException('NOT_FOUND'));
    expect(find.text('committee.notFoundTitle'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('rejected member (e.g. tapped the rejection push) sees the declined message, not "not found"',
      (t) async {
    // RLS hides the committee after a rejection, but the user's own row stays readable.
    await pumpShell(t, myStatus: MemberStatus.rejected, committeeError: const AppException('NOT_FOUND'));
    expect(find.text('committee.rejected'), findsOneWidget);
    expect(find.text('committee.rejectedBody'), findsOneWidget);
    expect(find.text('committee.notFoundTitle'), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    await t.tap(find.text('committee.toHome'));
    await t.pumpAndSettle();
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('no own row: not found', (t) async {
    await pumpShell(t, noMembership: true, committeeError: const AppException('NOT_FOUND'));
    expect(find.text('committee.notFoundTitle'), findsOneWidget);
  });

  testWidgets('removed member: not found', (t) async {
    await pumpShell(t, myStatus: MemberStatus.removed, committeeError: const AppException('NOT_FOUND'));
    expect(find.text('committee.notFoundTitle'), findsOneWidget);
  });

  testWidgets('network error on the committee: retry, not "not found"; retry recovers', (t) async {
    await pumpShell(t, committeeError: Exception('SocketException'), committeeFailures: 1);
    expect(find.text('committee.notFoundTitle'), findsNothing);
    expect(find.text('committee.retry'), findsOneWidget);
    await t.tap(find.text('committee.retry'));
    await t.pumpAndSettle();
    expect(find.byType(TabBar), findsOneWidget);
  });

  testWidgets('network error on my own row: retry, not "not found"', (t) async {
    await pumpShell(t, membershipError: Exception('timeout'));
    expect(find.text('committee.notFoundTitle'), findsNothing);
    expect(find.text('committee.retry'), findsOneWidget);
  });

  testWidgets('setup with no names: per-draw shows a dash and a hint, not "0 ৳"', (t) async {
    await pumpShell(t, c: committee(status: CommitteeStatus.setup), myRole: 'manager', members: [], rounds: []);
    expect(find.text('–'), findsOneWidget);
    expect(find.text('summary.potNoShares'), findsOneWidget);
    expect(find.text('summary.potEstimate'), findsNothing);
  });

  testWidgets('setup with names: per-draw shows the estimate', (t) async {
    await pumpShell(t, c: committee(status: CommitteeStatus.setup), myRole: 'manager', rounds: []);
    expect(find.text('–'), findsNothing);
    expect(find.text('summary.potEstimate'), findsOneWidget);
  });

  testWidgets('settings circle lines up with the content edge (not closer to the screen edge)', (t) async {
    await pumpShell(t, myRole: 'manager');
    final settings = t.getRect(find.byTooltip('committee.settings'));
    final tabs = t.getRect(find.byType(InsetBox).first);
    expect(settings.right, tabs.right);
    expect(t.view.physicalSize.width - settings.right, AppTopBar.sideInset);
  });
}
