import 'dart:async';

import 'package:draw_manager/core/surfaces.dart';
import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/committees/committee_models.dart';
import 'package:draw_manager/features/committees/committee_repository.dart';
import 'package:draw_manager/features/committees/providers.dart';
import 'package:draw_manager/features/home/home_screen.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:draw_manager/features/home/account_sheet.dart';
import 'package:draw_manager/widgets/app_mark.dart';
import 'package:draw_manager/widgets/common.dart';
import 'package:draw_manager/widgets/lang_toggle.dart';
import 'package:draw_manager/widgets/theme_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class FakeRepo extends Mock implements CommitteeRepository {}

class _SignOutSession extends SessionController {
  _SignOutSession._(super.client);
  factory _SignOutSession() {
    final client = MockClient();
    final auth = MockAuth();
    when(() => client.auth).thenReturn(auth);
    when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
    final s = _SignOutSession._(client);
    s.profile = MyProfile(
        id: 'u', fullName: 'করিম হোসেন', phone: '+8801812990011', emailVerified: false, mustChangePassword: false, isBlocked: false);
    return s;
  }

  bool signedOut = false;

  @override
  Future<void> signOut() async => signedOut = true;
}

SessionController fakeSession([String fullName = 'করিম হোসেন']) {
  final client = MockClient();
  final auth = MockAuth();
  when(() => client.auth).thenReturn(auth);
  when(() => auth.onAuthStateChange).thenAnswer((_) => const Stream<AuthState>.empty());
  final s = SessionController(client);
  s.profile = MyProfile(
      id: 'u', fullName: fullName, phone: '', emailVerified: false, mustChangePassword: false, isBlocked: false);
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

Future<void> pumpHome(WidgetTester t, List<CommitteeCard> cards,
    {DateTime? now, DateTime Function()? clock, FakeRepo? repoOverride, double width = 800, String userName = 'করিম হোসেন', SessionController? session}) async {
  t.view.physicalSize = Size(width, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = repoOverride ?? FakeRepo();
  if (repoOverride == null) when(() => repo.myCommittees()).thenAnswer((_) async => cards);
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(session ?? fakeSession(userName)),
      committeeRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(theme: buildTheme(), home: HomeScreen(clock: clock ?? () => now ?? DateTime.utc(2027, 1, 1, 3))),
  ));
  await t.pumpAndSettle();
}

/// The value shown in a countdown box (its digits row carries the whole value in its key).
String digitsIn(WidgetTester t, String boxKey) {
  final row = t.widget(find.descendant(
    of: find.byKey(ValueKey(boxKey)),
    matching: find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('digits:')),
  ));
  return (row.key! as ValueKey<String>).value.substring(7);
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
    // 1 Jan 09:00 -> 13 Jan 00:00 = 11 days 15 hours 0 minutes 0 seconds
    expect(find.byKey(const ValueKey('digits:১১')), findsOneWidget);
    expect(find.byKey(const ValueKey('digits:১৫')), findsOneWidget);
    expect(find.byKey(const ValueKey('digits:০০')), findsNWidgets(2));
    expect(find.text('home.seconds'), findsOneWidget);
    expect(find.text('করিম হোসেন'), findsOneWidget);
    expect(find.text('ক'), findsOneWidget);
  });

  testWidgets('countdown boxes are complete wells: content inside, closed bottom edge', (t) async {
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13), pot: 60000)]);
    for (final k in ['home.days', 'home.hours', 'home.minutes', 'home.seconds']) {
      final box = find.byKey(ValueKey('countdown-$k'));
      expect(box, findsOneWidget);
      final rect = t.getRect(box);
      final label = t.getRect(find.text(k));
      expect(label.bottom, lessThanOrEqualTo(rect.bottom - 6), reason: '$k label clears the bottom edge');
      final paint = t.widget<CustomPaint>(find.descendant(of: box, matching: find.byType(CustomPaint)).first);
      expect((paint.painter! as InsetPainter).edge, isNotNull);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('seconds tick down every second', (t) async {
    // Dhaka 09:00:30 on 1 Jan -> 13 Jan 00:00 = 11 d 14 h 59 m 30 s.
    var now = DateTime.utc(2027, 1, 1, 3, 0, 30);
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))], clock: () => now);
    String secs() => digitsIn(t, 'countdown-home.seconds');
    expect(secs(), '৩০');
    now = now.add(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(secs(), '২৯');
    expect(find.byKey(const ValueKey('digits:৫৯')), findsOneWidget);
    now = now.add(const Duration(seconds: 30));
    await t.pump(const Duration(seconds: 1));
    expect(secs(), '৫৯', reason: 'wraps to the next minute');
    expect(find.byKey(const ValueKey('digits:৫৮')), findsOneWidget);
  });

  testWidgets('a tick slides the new digit in without moving the boxes', (t) async {
    var now = DateTime.utc(2027, 1, 1, 3, 0, 30);
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))], clock: () => now);
    final secBox = find.byKey(const ValueKey('countdown-home.seconds'));
    final before = t.getRect(secBox);
    final minBefore = t.getRect(find.byKey(const ValueKey('countdown-home.minutes')));
    now = now.add(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.descendant(of: secBox, matching: find.byKey(const ValueKey('digits:২৯'))), findsOneWidget);
    expect(find.descendant(of: secBox, matching: find.text('৯')), findsOneWidget);
    expect(find.descendant(of: secBox, matching: find.text('০')), findsOneWidget, reason: 'the old digit is leaving');
    expect(t.getRect(secBox), before);
    expect(t.getRect(find.byKey(const ValueKey('countdown-home.minutes'))), minBefore);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.descendant(of: secBox, matching: find.text('০')), findsNothing);
  });

  testWidgets('loading shows a shimmer skeleton that fades out and stops once the data lands', (t) async {
    final repo = FakeRepo();
    final done = Completer<List<CommitteeCard>>();
    when(() => repo.myCommittees()).thenAnswer((_) => done.future);
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        sessionProvider.overrideWithValue(fakeSession()),
        committeeRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(theme: buildTheme(), home: HomeScreen(clock: () => DateTime.utc(2027, 1, 1, 3))),
    ));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(SkeletonList), findsOneWidget);
    expect(find.byType(AppLoader), findsNothing);
    expect(t.hasRunningAnimations, isTrue, reason: 'the shimmer sweeps');
    done.complete([card('কাছের', next: DateTime(2027, 1, 13), pot: 60000)]);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(find.byType(SkeletonList), findsOneWidget, reason: 'cross-fading out');
    await t.pumpAndSettle();
    expect(find.byType(SkeletonList), findsNothing);
    expect(find.text('কাছের · ৬০,০০০ ৳'), findsOneWidget);
  });

  testWidgets('countdown pauses while hidden (TickerMode off) and catches up when shown', (t) async {
    var now = DateTime.utc(2027, 1, 1, 3, 0, 30);
    Widget host(bool on) => MaterialApp(
          theme: buildTheme(),
          home: TickerMode(
            enabled: on,
            child: HeroCountdown(due: DateTime(2027, 1, 13), clock: () => now, bangla: false),
          ),
        );
    String secs() => digitsIn(t, 'countdown-home.seconds');
    await t.pumpWidget(host(false));
    expect(secs(), '30');
    now = now.add(const Duration(seconds: 5));
    await t.pump(const Duration(seconds: 5));
    expect(secs(), '30', reason: 'no ticks while hidden');
    await t.pumpWidget(host(true));
    expect(secs(), '25');
  });

  testWidgets('four countdown boxes fit at 360dp', (t) async {
    await pumpHome(t, [card('একটি বেশ লম্বা কমিটির নাম', next: DateTime(2027, 1, 13), pot: 60000)], width: 360);
    expect(t.takeException(), isNull);
    final first = t.getRect(find.byKey(const ValueKey('countdown-home.days')));
    final last = t.getRect(find.byKey(const ValueKey('countdown-home.seconds')));
    expect(first.left, greaterThanOrEqualTo(40));
    expect(last.right, lessThanOrEqualTo(320));
  });

  testWidgets('header shows the app mark and title, only the avatar on the right', (t) async {
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))], width: 360, userName: 'Test User 1');
    expect(t.takeException(), isNull);
    expect(find.byType(AppMark), findsOneWidget);
    expect(find.text('app.name'), findsOneWidget);
    expect(find.byType(ThemeToggle), findsNothing);
    expect(find.byType(LangToggle), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);
    final name = find.text('Test User 1');
    expect(name, findsOneWidget);
    expect(t.renderObject<RenderParagraph>(name).didExceedMaxLines, isFalse);
    final avatar = t.getRect(find.byKey(const ValueKey('home-avatar')));
    expect(avatar.right, lessThanOrEqualTo(360));
    expect(t.getRect(find.text('home.greeting.morning')).top, greaterThan(avatar.bottom));
    expect(t.getRect(name).top, greaterThan(t.getRect(find.text('home.greeting.morning')).top));
  });

  testWidgets('avatar opens the account sheet with language, theme and logout', (t) async {
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))], userName: 'Test User 1');
    await t.tap(find.byKey(const ValueKey('home-avatar')));
    await t.pumpAndSettle();
    expect(find.byType(AccountSheet), findsOneWidget);
    expect(find.byType(LangToggle), findsOneWidget);
    expect(find.byType(ThemeToggle), findsOneWidget);
    expect(find.text('account.language'), findsOneWidget);
    expect(find.text('account.theme'), findsOneWidget);
    expect(find.text('home.logout'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('logout asks first; confirm signs out through the session', (t) async {
    final session = _SignOutSession();
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))], session: session);
    await t.tap(find.byKey(const ValueKey('home-avatar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('account-logout')));
    await t.pumpAndSettle();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.text('account.logoutTitle'), findsOneWidget);
    expect(session.signedOut, isFalse, reason: 'nothing happens before the answer');
    await t.tap(find.text('common.logout'));
    await t.pumpAndSettle();
    expect(session.signedOut, isTrue);
    expect(find.byType(AppDialog), findsNothing);
    expect(find.byType(AccountSheet), findsNothing);
  });

  testWidgets('logout cancel keeps the user signed in and the sheet open', (t) async {
    final session = _SignOutSession();
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))], session: session);
    await t.tap(find.byKey(const ValueKey('home-avatar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('account-logout')));
    await t.pumpAndSettle();
    await t.tap(find.text('common.cancel'));
    await t.pumpAndSettle();
    expect(session.signedOut, isFalse);
    expect(find.byType(AppDialog), findsNothing);
    expect(find.byType(AccountSheet), findsOneWidget);
  });

  testWidgets('long name does not overflow the header at 360dp', (t) async {
    await pumpHome(t, [card('কাছের', next: DateTime(2027, 1, 13))],
        width: 360, userName: 'Mohammad Abdur Rahim Chowdhury');
    expect(t.takeException(), isNull);
    expect(find.text('Mohammad Abdur Rahim Chowdhury'), findsOneWidget);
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

  testWidgets('blocked committee is skipped by the hero', (t) async {
    await pumpHome(t, [
      card('বন্ধ', blocked: true, next: DateTime(2027, 1, 5), pot: 1000),
      card('চালু', next: DateTime(2027, 2, 5), pot: 2000),
    ]);
    expect(find.text('চালু · ২,০০০ ৳'), findsOneWidget);
    expect(find.textContaining('বন্ধ · '), findsNothing);
  });

  testWidgets('overdue round shows the overdue label, not a countdown', (t) async {
    await pumpHome(t, [card('দেরি', next: DateTime(2026, 12, 25), pot: 5000), card('পরে', next: DateTime(2027, 3, 1), pot: 1)]);
    expect(find.text('home.drawOverdue'), findsOneWidget);
    expect(find.text('home.nextDraw'), findsNothing);
    expect(find.text('দেরি · ৫,০০০ ৳'), findsOneWidget);
  });

  testWidgets('draw today shows the today label', (t) async {
    await pumpHome(t, [card('আজকের', next: DateTime(2027, 1, 1), pot: 5000)]);
    expect(find.text('home.drawToday'), findsOneWidget);
    expect(find.text('home.nextDraw'), findsNothing);
  });

  testWidgets('future draw still shows the countdown', (t) async {
    await pumpHome(t, [card('ভবিষ্যৎ', next: DateTime(2027, 1, 2), pot: 5000)]);
    expect(find.text('home.nextDraw'), findsOneWidget);
    expect(find.text('home.drawToday'), findsNothing);
    expect(find.text('home.drawOverdue'), findsNothing);
  });

  testWidgets('error state shows a message and retry reloads', (t) async {
    final repo = FakeRepo();
    var calls = 0;
    when(() => repo.myCommittees()).thenAnswer((_) async {
      if (++calls == 1) throw Exception('boom');
      return [card('ফিরেছে')];
    });
    await pumpHome(t, const [], repoOverride: repo);
    expect(find.text('home.retry'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    await t.tap(find.text('home.retry'));
    await t.pumpAndSettle();
    expect(find.text('ফিরেছে'), findsOneWidget);
    expect(calls, 2);
  });
}
