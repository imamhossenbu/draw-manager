import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:draw_manager/core/theme.dart';
import 'package:draw_manager/features/notifications/notification_models.dart';
import 'package:draw_manager/features/notifications/notification_providers.dart';
import 'package:draw_manager/features/notifications/notification_repository.dart';
import 'package:draw_manager/features/notifications/notifications_screen.dart';
import 'package:draw_manager/features/notifications/push_service.dart';
import 'package:draw_manager/features/session/session_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'committee_shell_test.dart' show fakeSession;

/// Records every call; pages are served from [all] newest first, like the server.
class FakeNotifRepo implements NotificationRepository {
  FakeNotifRepo(this.all, {this.unread});
  List<AppNotification> all;
  int? unread;
  Object? pageError;
  final pageCalls = <({NotificationCursor? before, int limit})>[];
  final marked = <List<String>>[];
  var markedAll = 0;
  var unreadCalls = 0;

  @override
  Future<List<AppNotification>> page({NotificationCursor? before, int limit = 30}) async {
    pageCalls.add((before: before, limit: limit));
    final err = pageError;
    if (err != null) throw err;
    // Same order as the server: (created_at, id) descending, strictly after the cursor.
    final sorted = [...all]..sort((a, b) {
        final c = b.createdAt.compareTo(a.createdAt);
        return c != 0 ? c : b.id.compareTo(a.id);
      });
    bool after(AppNotification n) {
      if (before == null) return true;
      final c = DateTime.parse(before.createdAt).compareTo(n.createdAt);
      return c > 0 || (c == 0 && n.id.compareTo(before.id) < 0);
    }
    return sorted.where(after).take(limit).toList();
  }

  @override
  Future<int> unreadCount() async {
    unreadCalls++;
    return unread ?? all.where((n) => n.readAt == null).length;
  }

  @override
  Future<void> markRead(List<String> ids) async => marked.add(ids);

  @override
  Future<void> markAllRead() async => markedAll++;
}

AppNotification note(String id, String kind,
        {Map<String, dynamic> data = const {}, DateTime? at, bool read = false, String? committeeId, String? committeeName}) =>
    AppNotification(
      id: id,
      kind: kind,
      committeeId: committeeId,
      committeeName: committeeName,
      data: data,
      createdAt: at ?? DateTime.utc(2026, 12, 13, 6),
      readAt: read ? DateTime.utc(2026, 12, 13, 7) : null,
    );

/// A tiny translator over bn.json with `{name}` placeholders, to check the real wording.
String Function(String, {Map<String, String>? args}) bnTr() {
  final json = jsonDecode(File('assets/translations/bn.json').readAsStringSync()) as Map<String, dynamic>;
  return (key, {args}) {
    dynamic v = json;
    for (final part in key.split('.')) {
      v = (v as Map<String, dynamic>)[part];
    }
    var s = v as String;
    args?.forEach((k, val) => s = s.replaceAll('{$k}', val));
    return s;
  };
}

/// Pumps the bell on a fake "home" and the screen as a router route; committee routes echo their location.
Future<(FakeNotifRepo, List<String>)> pumpApp(WidgetTester t, FakeNotifRepo repo, {Widget? home, String start = '/home'}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final seen = <String>[];
  final router = GoRouter(initialLocation: start, routes: [
    GoRoute(path: '/home', builder: (_, _) => Scaffold(body: Center(child: home ?? const NotificationBell()))),
    GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
    GoRoute(
      path: '/c/:id',
      builder: (_, s) {
        seen.add(s.uri.toString());
        return Scaffold(body: Text('committee ${s.uri}'));
      },
    ),
  ]);
  addTearDown(router.dispose);
  await t.pumpWidget(ProviderScope(
    overrides: [
      sessionProvider.overrideWithValue(fakeSession()),
      notificationRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
  ));
  await t.pumpAndSettle();
  return (repo, seen);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('bell', () {
    testWidgets('shows the unread count in Bangla digits', (t) async {
      await pumpApp(t, FakeNotifRepo([], unread: 3));
      expect(find.text('৩'), findsOneWidget);
    });

    testWidgets('caps at ৯৯+ above 99 and shows 99 itself', (t) async {
      await pumpApp(t, FakeNotifRepo([], unread: 120));
      expect(find.text('৯৯+'), findsOneWidget);
    });

    testWidgets('99 is shown as ৯৯', (t) async {
      await pumpApp(t, FakeNotifRepo([], unread: 99));
      expect(find.text('৯৯'), findsOneWidget);
      expect(find.text('৯৯+'), findsNothing);
    });

    testWidgets('no badge when nothing is unread', (t) async {
      await pumpApp(t, FakeNotifRepo([], unread: 0));
      expect(find.byKey(const ValueKey('bell-badge')), findsNothing);
    });

    testWidgets('tap opens /notifications; coming back refreshes the count', (t) async {
      final repo = FakeNotifRepo([note('a', 'broadcast', data: {'title': 'T', 'body': 'B'})], unread: 1);
      await pumpApp(t, repo);
      final before = repo.unreadCalls;
      await t.tap(find.byKey(const ValueKey('home-bell')));
      await t.pumpAndSettle();
      expect(find.text('notifications.title'), findsOneWidget);
      repo.unread = 0;
      await t.tap(find.byTooltip('common.back'));
      await t.pumpAndSettle();
      expect(repo.unreadCalls, greaterThan(before));
      expect(find.byKey(const ValueKey('bell-badge')), findsNothing);
    });

    testWidgets('a failing count shows no badge and no error', (t) async {
      final repo = _ThrowingCount();
      await pumpApp(t, repo);
      expect(find.byKey(const ValueKey('bell-badge')), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  group('screen', () {
    Future<FakeNotifRepo> open(WidgetTester t, FakeNotifRepo repo) async {
      await pumpApp(t, repo, start: '/notifications');
      return repo;
    }

    testWidgets('lists newest first and marks unread rows', (t) async {
      final repo = FakeNotifRepo([
        note('n2', 'broadcast', data: {'title': 'নতুন', 'body': 'b'}, at: DateTime.utc(2026, 12, 13, 8)),
        note('n1', 'broadcast', data: {'title': 'পুরনো', 'body': 'b'}, at: DateTime.utc(2026, 12, 12, 8), read: true),
      ]);
      await open(t, repo);
      expect(t.getTopLeft(find.text('নতুন')).dy, lessThan(t.getTopLeft(find.text('পুরনো')).dy));
      expect(find.byKey(const ValueKey('unread-dot:n2')), findsOneWidget);
      expect(find.byKey(const ValueKey('unread-dot:n1')), findsNothing);
      expect(repo.pageCalls.single.limit, 30);
      expect(repo.pageCalls.single.before, isNull);
    });

    testWidgets('tapping a broadcast marks it read and opens a sheet with the full message', (t) async {
      final body = 'লম্বা বার্তা ${'ক' * 400} শেষ';
      final repo = FakeNotifRepo([
        note('b1', 'broadcast', data: {'title': 'ঘোষণা', 'body': body, 'broadcast_id': 'x'}),
      ]);
      await open(t, repo);
      await t.tap(find.text('ঘোষণা'));
      await t.pumpAndSettle();
      expect(repo.marked, [
        ['b1']
      ]);
      expect(t.widget<Text>(find.byKey(const ValueKey('sheet-body'))).data, body, reason: 'the sheet shows all of it');
      expect(find.byKey(const ValueKey('unread-dot:b1')), findsNothing);
    });

    testWidgets('an already read row is not marked again', (t) async {
      final repo = FakeNotifRepo([note('b1', 'broadcast', data: {'title': 'ঘোষণা', 'body': 'b'}, read: true)]);
      await open(t, repo);
      await t.tap(find.text('ঘোষণা'));
      await t.pumpAndSettle();
      expect(repo.marked, isEmpty);
    });

    testWidgets('a draw_result opens its committee on the draw tab and marks read', (t) async {
      final repo = FakeNotifRepo([
        note('d1', 'draw_result',
            committeeId: 'c1', committeeName: 'সমিতি', data: {'round_number': 2, 'label': 'রহিম', 'pot': 60000}),
      ]);
      await open(t, repo);
      await t.tap(find.text('notifications.kinds.draw_result.title'));
      await t.pumpAndSettle();
      expect(repo.marked.single, ['d1']);
      expect(find.text('committee /c/c1?tab=draw'), findsOneWidget);
    });

    testWidgets('a payment opens the instalments tab', (t) async {
      await open(t, FakeNotifRepo([note('p1', 'payment_recorded', committeeId: 'c1', data: {'label': 'ক', 'amount': 500, 'round_number': 1})]));
      await t.tap(find.text('notifications.kinds.payment_recorded.title'));
      await t.pumpAndSettle();
      expect(find.text('committee /c/c1?tab=kisti'), findsOneWidget);
    });

    testWidgets('a join approval opens the committee summary', (t) async {
      await open(t, FakeNotifRepo([note('j1', 'join_approved', committeeId: 'c2', data: {'committee_name': 'স'})]));
      await t.tap(find.text('notifications.kinds.join_approved.title'));
      await t.pumpAndSettle();
      expect(find.text('committee /c/c2'), findsOneWidget);
    });

    testWidgets('empty list shows the empty state', (t) async {
      await open(t, FakeNotifRepo([]));
      expect(find.text('notifications.empty.title'), findsOneWidget);
      expect(find.text('notifications.empty.body'), findsOneWidget);
    });

    testWidgets('an error shows the friendly message and retry loads again', (t) async {
      final repo = FakeNotifRepo([note('b1', 'broadcast', data: {'title': 'ঘোষণা', 'body': 'b'})])
        ..pageError = Exception('boom');
      await open(t, repo);
      expect(find.text('notifications.retry'), findsOneWidget);
      repo.pageError = null;
      await t.tap(find.text('notifications.retry'));
      await t.pumpAndSettle();
      expect(find.text('ঘোষণা'), findsOneWidget);
    });

    testWidgets('shows a skeleton while loading', (t) async {
      final repo = _SlowRepo();
      t.view.physicalSize = const Size(800, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          sessionProvider.overrideWithValue(fakeSession()),
          notificationRepositoryProvider.overrideWithValue(repo),
        ],
        child: MaterialApp(theme: buildTheme(), home: const NotificationsScreen()),
      ));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const ValueKey('notifications-skeleton')), findsOneWidget);
      repo.done.complete([]);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('notifications-skeleton')), findsNothing);
    });

    testWidgets('mark all read: disabled with nothing unread, marks everything otherwise', (t) async {
      final read = FakeNotifRepo([note('a', 'broadcast', data: {'title': 'এ', 'body': 'b'}, read: true)], unread: 0);
      await open(t, read);
      await t.tap(find.byTooltip('notifications.markAll'));
      await t.pumpAndSettle();
      expect(read.markedAll, 0);
    });

    testWidgets('mark all read clears the dots and calls the server once', (t) async {
      final repo = FakeNotifRepo([
        note('a', 'broadcast', data: {'title': 'এ', 'body': 'b'}),
        note('b', 'broadcast', data: {'title': 'বি', 'body': 'b'}, at: DateTime.utc(2026, 12, 12)),
      ]);
      await open(t, repo);
      expect(find.byKey(const ValueKey('unread-dot:a')), findsOneWidget);
      await t.tap(find.byTooltip('notifications.markAll'));
      await t.pumpAndSettle();
      expect(repo.markedAll, 1);
      expect(find.byKey(const ValueKey('unread-dot:a')), findsNothing);
      expect(find.byKey(const ValueKey('unread-dot:b')), findsNothing);
    });

    testWidgets('scrolling to the end loads the next page with before = last created_at', (t) async {
      final all = [
        for (var i = 0; i < 45; i++)
          note('n$i', 'broadcast', data: {'title': 'নোট $i', 'body': 'b'}, at: DateTime.utc(2026, 12, 13).subtract(Duration(hours: i)), read: true),
      ];
      final repo = FakeNotifRepo(all, unread: 0);
      await open(t, repo);
      expect(repo.pageCalls, hasLength(1));
      await t.drag(find.byType(Scrollable).first, const Offset(0, -20000));
      await t.pumpAndSettle();
      expect(repo.pageCalls, hasLength(2));
      expect(repo.pageCalls[1].before, all[29].cursor);
      await t.drag(find.byType(Scrollable).first, const Offset(0, -20000));
      await t.pumpAndSettle();
      expect(find.text('নোট 44'), findsOneWidget);
      expect(repo.pageCalls, hasLength(2), reason: 'the short last page ends it');
    });

    testWidgets('rows sharing one created_at across the page boundary each appear exactly once', (t) async {
      final same = DateTime.utc(2026, 12, 13, 6);
      // 35 rows at the same instant (ids n00..n34): the 30-row page ends in the middle of the tie.
      final all = [
        for (var i = 0; i < 35; i++)
          note('n${i.toString().padLeft(2, '0')}', 'broadcast', data: {'title': 'নোট $i', 'body': 'b'}, at: same, read: true),
      ];
      final repo = FakeNotifRepo(all, unread: 0);
      await open(t, repo);
      for (var k = 0; k < 3; k++) {
        await t.drag(find.byType(Scrollable).first, const Offset(0, -20000));
        await t.pumpAndSettle();
      }
      expect(repo.pageCalls, hasLength(2));
      expect(repo.pageCalls[1].before!.id, 'n05', reason: 'cursor carries the id of the last row of page 1');
      // The two pages the screen asked for, replayed: together every row exactly once.
      final p1 = await repo.page(limit: 30);
      final p2 = await repo.page(before: p1.last.cursor, limit: 30);
      expect([...p1, ...p2].map((n) => n.id).toList()..sort(), all.map((n) => n.id).toList());
    });

    testWidgets('pull to refresh reloads from the first page', (t) async {
      final repo = FakeNotifRepo([note('a', 'broadcast', data: {'title': 'এ', 'body': 'b'}, read: true)]);
      await open(t, repo);
      await t.drag(find.byType(ListView), const Offset(0, 2300));
      await t.pumpAndSettle();
      expect(repo.pageCalls, hasLength(2));
      expect(repo.pageCalls.last.before, isNull);
    });
  });

  group('text', () {
    ({String title, String body}) text(String kind, Map<String, dynamic> data, {String? committee}) =>
        notificationText(note('x', kind, data: data, committeeName: committee), bangla: true, tr: bnTr());

    test('every kind reads like its push (send-push/text.ts)', () {
      var r = text('join_request', {'display_name': 'রহিম', 'committee_name': 'আলো'});
      expect((r.title, r.body), ('নতুন যোগদানের অনুরোধ', 'রহিম · আলো'));
      r = text('join_approved', {'committee_name': 'আলো'});
      expect((r.title, r.body), ('অনুরোধ গৃহীত', 'আলো-এ আপনাকে যুক্ত করা হয়েছে'));
      r = text('join_rejected', {'committee_name': 'আলো'});
      expect((r.title, r.body), ('অনুরোধ গৃহীত হয়নি', 'আলো-এ যোগদানের অনুরোধ বাতিল হয়েছে'));
      r = text('payment_recorded', {'label': 'রহিম', 'amount': 500, 'round_number': 2});
      expect((r.title, r.body), ('কিস্তি জমা হয়েছে', 'রহিম · ৫০০ ৳ · ২য় ড্র'));
      r = text('payment_recorded', {'label': 'রহিম', 'amount': 3500, 'from_day': '2026-12-01', 'to_day': '2026-12-07'});
      expect(r.body, 'রহিম · ১–৭ ডিসেম্বরের কিস্তি (৩,৫০০ ৳) জমা হয়েছে');
      r = text('payment_recorded', {'label': 'রহিম', 'amount': 100, 'from_day': '2026-12-05', 'to_day': '2026-12-05'});
      expect(r.body, 'রহিম · ৫ ডিসেম্বরের কিস্তি (১০০ ৳) জমা হয়েছে');
      r = text('payment_recorded', {'label': 'রহিম', 'amount': 900, 'from_day': '2026-11-28', 'to_day': '2026-12-03'});
      expect(r.body, 'রহিম · ২৮ নভেম্বর–৩ ডিসেম্বরের কিস্তি (৯০০ ৳) জমা হয়েছে');
      r = text('draw_result', {'round_number': 3, 'label': 'রহিম', 'pot': 60000});
      expect((r.title, r.body), ('৩য় ড্রয়ের ফল', 'রহিম পেয়েছেন ৬০,০০০ ৳'));
      r = text('draw_excluded', {'label': 'রহিম'});
      expect((r.title, r.body), ('এই ড্রতে বাদ', 'রহিম-এর কিস্তি বাকি থাকায় চাকায় নেই'));
      r = text('draw_cancelled', {'round_number': 4, 'label': 'রহিম', 'reason': 'ভুল'});
      expect((r.title, r.body), ('৪র্থ ড্র বাতিল', 'বাতিল: রহিম, কারণ: ভুল'));
      r = text('draw_cancelled', {'round_number': 4, 'reason': 'ভুল'});
      expect(r.body, 'ভুল');
      r = text('date_changed', {'round_number': 1, 'scheduled_date': '2026-12-25'});
      expect((r.title, r.body), ('ড্রয়ের তারিখ বদলেছে', '১ম ড্র এখন ২৫ ডিসেম্বর, শুক্রবার'));
      r = text('pot_changed', {'committee_name': 'আলো', 'round_number': 6, 'pot': 120000});
      expect((r.title, r.body), ('ড্রয়ের টাকা বদলেছে', 'আলো · ৬ষ্ঠ ড্রয়ে বিজয়ী পাবে ১,২০,০০০ ৳'));
      r = text('payout_given', {'label': 'রহিম', 'pot': 60000});
      expect((r.title, r.body), ('টাকা বুঝিয়ে দেওয়া হয়েছে', 'রহিম · ৬০,০০০ ৳'));
      r = text('reminder_due', {'label': 'রহিম', 'scheduled_date': '2026-12-25'});
      expect((r.title, r.body), ('কিস্তি বাকি', 'রহিম · ড্র ২৫ ডিসেম্বর, শুক্রবার'));
      r = text('reminder_due', {'label': 'রহিম', 'round_number': 2, 'days': 3, 'amount': 100});
      expect(r.body, 'রহিম · ২য় ড্রয়ের ৩ দিনের কিস্তি বাকি (৩০০ ৳)');
      r = text('draw_today', {'committee_name': 'আলো', 'round_number': 2});
      expect((r.title, r.body), ('আজ ড্র', 'আলো · ২য় ড্র'));
      r = text('manager_changed', {'committee_name': 'আলো', 'manager_name': 'করিম'});
      expect((r.title, r.body), ('ম্যানেজার বদলেছে', 'আলো · নতুন ম্যানেজার করিম'));
    });

    test('broadcast shows the admin words; an unknown kind falls back to the app name and committee', () {
      var r = text('broadcast', {'title': 'ঘোষণা', 'body': 'পুরো বার্তা'});
      expect((r.title, r.body), ('ঘোষণা', 'পুরো বার্তা'));
      r = text('mystery', {}, committee: 'আলো');
      expect((r.title, r.body), ('Draw Manager', 'আলো'));
    });

    test('the committee name falls back to the joined committees row when data has none', () {
      final r = text('draw_today', {'round_number': 1}, committee: 'জোড়া');
      expect(r.body, 'জোড়া · ১ম ড্র');
    });
  });

  group('model', () {
    test('fromJson reads the joined committee name and timestamps', () {
      final n = AppNotification.fromJson({
        'id': 'i',
        'kind': 'draw_result',
        'committee_id': 'c',
        'committees': {'name': 'আলো'},
        'data': {'pot': 1},
        'created_at': '2026-12-13T06:00:00+00:00',
        'read_at': null,
      });
      expect((n.id, n.committeeId, n.committeeName, n.isRead), ('i', 'c', 'আলো', false));
      expect(n.createdAt, DateTime.utc(2026, 12, 13, 6));
      final b = AppNotification.fromJson({'id': 'j', 'kind': 'broadcast', 'committee_id': null, 'committees': null, 'data': null, 'created_at': '2026-12-13T06:00:00Z', 'read_at': '2026-12-13T07:00:00Z'});
      expect((b.committeeId, b.committeeName, b.isRead), (null, null, true));
      expect(b.data, isEmpty);
    });
  });

  group('repository', () {
    test('page asks for newest first with before and limit; read marks go to the rpcs', () async {
      final remote = _Remote();
      final repo = NotificationRepository(remote);
      const cursor = (createdAt: '2026-12-13T06:00:00.123456+00:00', id: 'z');
      await repo.page(before: cursor, limit: 30);
      expect(remote.rowsArgs, (before: cursor, limit: 30));
      await repo.page();
      expect(remote.rowsArgs, (before: null, limit: 30));
      expect(await repo.unreadCount(), 7);
      await repo.markRead(['a', 'b']);
      await repo.markAllRead();
      expect(remote.rpcs.map((c) => c.$1), ['mark_notifications_read', 'mark_all_notifications_read']);
      expect(remote.rpcs[0].$2, {'p_ids': ['a', 'b']});
      expect(remote.rpcs[1].$2, isEmpty);
    });

    test('markRead with no ids calls nothing', () async {
      final remote = _Remote();
      await NotificationRepository(remote).markRead([]);
      expect(remote.rpcs, isEmpty);
    });
  });

  group('push', () {
    test('a broadcast tap opens /notifications once ready, and only once', () {
      final push = PushService()..handleTapData({'kind': 'broadcast'});
      expect(push.pendingCommittee.value, isNull, reason: 'a broadcast has no committee');
      final opened = <String>[];
      expect(openPendingNotifications(push, ready: false, go: opened.add), isFalse);
      expect(opened, isEmpty);
      expect(openPendingNotifications(push, ready: true, go: opened.add), isTrue);
      expect(opened, ['/notifications']);
      expect(openPendingNotifications(push, ready: true, go: opened.add), isFalse);
    });

    test('other kinds do not open the list; a committee push is unchanged', () {
      final push = PushService()..handleTapData({'kind': 'draw_result', 'committee_id': 'c1'});
      final opened = <String>[];
      expect(openPendingNotifications(push, ready: true, go: opened.add), isFalse);
      expect(openPendingCommittee(push, ready: true, go: opened.add), 'c1');
      expect(opened, ['/c/c1?tab=draw']);
    });
  });
}

class _Remote implements NotificationRemote {
  ({NotificationCursor? before, int limit})? rowsArgs;
  final rpcs = <(String, Map<String, dynamic>)>[];

  @override
  Future<List<Map<String, dynamic>>> rows({NotificationCursor? before, required int limit}) async {
    rowsArgs = (before: before, limit: limit);
    return [];
  }

  @override
  Future<int> unread() async => 7;

  @override
  Future<void> rpc(String fn, Map<String, dynamic> params) async => rpcs.add((fn, params));
}

class _ThrowingCount extends FakeNotifRepo {
  _ThrowingCount() : super([]);
  @override
  Future<int> unreadCount() async => throw Exception('offline');
}

class _SlowRepo extends FakeNotifRepo {
  _SlowRepo() : super([]);
  final done = Completer<List<AppNotification>>();
  @override
  Future<List<AppNotification>> page({NotificationCursor? before, int limit = 30}) => done.future;
}
