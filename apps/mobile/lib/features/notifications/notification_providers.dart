import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../session/session_controller.dart';
import 'notification_models.dart';
import 'notification_repository.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => NotificationRepository.forClient(ref.watch(sessionProvider).client),
);

/// The bell's number. A failure counts as zero: the bell just shows no badge.
final unreadCountProvider = FutureProvider.autoDispose<int>(
  (ref) async {
    try {
      return await ref.watch(notificationRepositoryProvider).unreadCount();
    } catch (e) {
      debugPrint('unread count failed: $e');
      return 0;
    }
  },
  retry: (_, _) => null,
);

const notificationsPageSize = 30;

class NotificationsState {
  const NotificationsState({required this.items, required this.hasMore, this.loadingMore = false, this.moreFailed = false});
  final List<AppNotification> items;

  /// False once a page came back shorter than [notificationsPageSize].
  final bool hasMore;
  final bool loadingMore;

  /// The last "next page" failed; scrolling to the end tries again.
  final bool moreFailed;

  bool get anyUnread => items.any((n) => !n.isRead);

  NotificationsState copyWith({List<AppNotification>? items, bool? hasMore, bool? loadingMore, bool? moreFailed}) =>
      NotificationsState(
        items: items ?? this.items,
        hasMore: hasMore ?? this.hasMore,
        loadingMore: loadingMore ?? this.loadingMore,
        moreFailed: moreFailed ?? this.moreFailed,
      );
}

/// The list, newest first, a page at a time. autoDispose: leaving the screen drops it, so another
/// user never sees it. No automatic retry: the screen shows the error with a retry button.
final notificationsProvider = AsyncNotifierProvider.autoDispose<NotificationsController, NotificationsState>(
  NotificationsController.new,
  retry: (_, _) => null,
);

class NotificationsController extends AsyncNotifier<NotificationsState> {
  NotificationRepository get _repo => ref.read(notificationRepositoryProvider);

  @override
  Future<NotificationsState> build() async {
    final first = await ref.watch(notificationRepositoryProvider).page(limit: notificationsPageSize);
    return NotificationsState(items: first, hasMore: first.length >= notificationsPageSize);
  }

  /// The next page, before the oldest row loaded. Does nothing while one is coming or at the end.
  Future<void> loadMore() async {
    final cur = state.value;
    if (cur == null || !cur.hasMore || cur.loadingMore || cur.items.isEmpty) return;
    state = AsyncData(cur.copyWith(loadingMore: true, moreFailed: false));
    try {
      final next = await _repo.page(before: cur.items.last.createdAt, limit: notificationsPageSize);
      final now = state.value ?? cur;
      state = AsyncData(now.copyWith(
        items: [...now.items, ...next],
        hasMore: next.length >= notificationsPageSize,
        loadingMore: false,
      ));
    } catch (e) {
      debugPrint('notifications next page failed: $e');
      state = AsyncData((state.value ?? cur).copyWith(loadingMore: false, moreFailed: true));
    }
  }

  /// Marks [n] read at once (the row updates first) and tells the server. A failure is only logged:
  /// opening the notification must never be blocked by it, and the count is read again from the server.
  Future<void> markRead(AppNotification n) async {
    final cur = state.value;
    if (cur == null || n.isRead) return;
    final at = DateTime.now().toUtc();
    state = AsyncData(cur.copyWith(items: [for (final x in cur.items) x.id == n.id ? x.markedRead(at) : x]));
    try {
      await _repo.markRead([n.id]);
    } catch (e) {
      debugPrint('mark read failed: $e');
    }
    ref.invalidate(unreadCountProvider);
  }

  /// Marks everything read (server first, so a failure leaves the dots and throws to the screen).
  Future<void> markAllRead() async {
    await _repo.markAllRead();
    final cur = state.value;
    if (cur != null) {
      final at = DateTime.now().toUtc();
      state = AsyncData(cur.copyWith(items: [for (final x in cur.items) x.markedRead(at)]));
    }
    ref.invalidate(unreadCountProvider);
  }
}
