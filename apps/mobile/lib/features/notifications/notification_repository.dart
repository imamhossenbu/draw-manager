import 'package:supabase_flutter/supabase_flutter.dart';

import 'notification_models.dart';

/// The raw queries behind the repository; faked in tests.
abstract class NotificationRemote {
  /// `notifications` rows (own, RLS) ordered by (created_at, id) descending, strictly after
  /// [before] in that order when given.
  Future<List<Map<String, dynamic>>> rows({NotificationCursor? before, required int limit});

  /// How many of my rows have no `read_at`.
  Future<int> unread();

  Future<void> rpc(String fn, Map<String, dynamic> params);
}

class SupabaseNotificationRemote implements NotificationRemote {
  SupabaseNotificationRemote(this._c);
  final SupabaseClient _c;

  @override
  Future<List<Map<String, dynamic>>> rows({NotificationCursor? before, required int limit}) async {
    var q = _c.from('notifications').select(AppNotification.columns);
    if (before != null) {
      final t = before.createdAt, id = before.id;
      q = q.or('created_at.lt.$t,and(created_at.eq.$t,id.lt.$id)');
    }
    return (await q.order('created_at', ascending: false).order('id', ascending: false).limit(limit) as List)
        .cast<Map<String, dynamic>>();
  }

  @override
  Future<int> unread() async =>
      (await _c.from('notifications').select('id').isFilter('read_at', null).count(CountOption.exact)).count;

  @override
  Future<void> rpc(String fn, Map<String, dynamic> params) async {
    await _c.rpc(fn, params: params);
  }
}

class NotificationRepository {
  NotificationRepository(this._remote);

  factory NotificationRepository.forClient(SupabaseClient client) =>
      NotificationRepository(SupabaseNotificationRemote(client));

  final NotificationRemote _remote;

  /// My notifications, newest first; with [before] (the last row's `cursor`) the next page.
  Future<List<AppNotification>> page({NotificationCursor? before, int limit = 30}) async {
    final rows = await _remote.rows(before: before, limit: limit);
    return rows.map(AppNotification.fromJson).toList();
  }

  Future<int> unreadCount() => _remote.unread();

  Future<void> markRead(List<String> ids) async {
    if (ids.isEmpty) return;
    await _remote.rpc('mark_notifications_read', {'p_ids': ids});
  }

  Future<void> markAllRead() => _remote.rpc('mark_all_notifications_read', {});
}
