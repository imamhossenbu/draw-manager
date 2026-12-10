import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/home/home_screen.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class FakeRepo extends Mock implements CommitteeRepository {}

SessionController fakeSession() {
  final client = MockClient();
  final auth = MockAuth();
  when(() => client.auth).thenReturn(auth);
  when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
  final s = SessionController(client);
  s.profile = const MyProfile(
      id: 'u', fullName: 'করিম হোসেন', phone: '', emailVerified: false, mustChangePassword: false, isBlocked: false);
  return s;
}

CommitteeCard card(String name,
        {MemberStatus st = MemberStatus.approved, DateTime? next, int? pot, bool blocked = false, String role = 'member'}) =>
    CommitteeCard(
      committeeId: name,
      name: name,
      myRole: role,
      myStatus: st,
      committeeStatus: CommitteeStatus.running,
      isBlocked: blocked,
      totalShares: st == MemberStatus.approved ? 10 : null,
      myShares: st == MemberStatus.approved ? 2 : null,
      drawnRounds: st == MemberStatus.approved ? 4 : null,
      totalRounds: st == MemberStatus.approved ? 12 : null,
      nextDrawDate: next,
      nextPot: pot,
    );

Future<void> pumpHome(WidgetTester t, List<CommitteeCard> cards, {DateTime? now}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = FakeRepo();
  when(() => repo.myCommittees()).thenAnswer((_) async => cards);
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(fakeSession()),
      committeeRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(theme: buildTheme(), home: HomeScreen(clock: () => now ?? DateTime(2027, 1, 1, 9))),
  ));
  await t.pumpAndSettle();
}

// No EasyLocalization here: tr() returns the key.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('hero counts down to the nearest next draw across committees', (t) async {
    await pumpHome(t, [
      card('দূরের', next: DateTime(2027, 3, 1), pot: 90000),
      card('কাছের', next: DateTime(2027, 1, 13), pot: 60000, role: 'manager'),
      card('অপেক্ষা', st: MemberStatus.pending),
    ]);
    expect(find.text('home.nextDraw'), findsOneWidget);
    expect(find.text('কাছের · ৬০,০০০ ৳'), findsOneWidget);
    // 1 Jan 09:00 -> 13 Jan 00:00 = 11 days 15 hours 0 minutes
    expect(find.text('১১'), findsOneWidget);
    expect(find.text('১৫'), findsOneWidget);
    expect(find.text('০০'), findsOneWidget);
    expect(find.text('করিম হোসেন'), findsOneWidget);
    expect(find.text('ক'), findsOneWidget);
  });

  testWidgets('pending card shows the waiting chip, no numbers', (t) async {
    await pumpHome(t, [card('পরিবার', st: MemberStatus.pending)]);
    expect(find.textContaining('পরিবার', findRichText: true), findsOneWidget);
    expect(find.textContaining('home.pending', findRichText: true), findsOneWidget);
    expect(find.text('home.nextDraw'), findsNothing);
  });

  testWidgets('progress circle and blocked chip', (t) async {
    await pumpHome(t, [card('ব্লক', blocked: true, next: DateTime(2027, 2, 1))]);
    expect(find.text('৪/১২'), findsOneWidget);
    expect(find.text('home.blocked'), findsOneWidget);
  });

  testWidgets('a rejected card is never shown', (t) async {
    await pumpHome(t, [card('ভালো'), card('প্রত্যাখ্যাত', st: MemberStatus.rejected)]);
    expect(find.text('ভালো'), findsOneWidget);
    expect(find.text('প্রত্যাখ্যাত'), findsNothing);
  });

  testWidgets('empty home shows both buttons', (t) async {
    await pumpHome(t, []);
    expect(find.text('home.create'), findsOneWidget);
    expect(find.text('home.join'), findsOneWidget);
    expect(find.text('home.emptyTitle'), findsOneWidget);
  });
}
