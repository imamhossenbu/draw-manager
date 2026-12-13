import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_shell.dart' show committeeLocation;
import 'notification_models.dart';
import 'notification_providers.dart';
import 'push_service.dart' show tabForPushKind;

/// The bell in the home header: opens the list, with the unread count on it (৯৯+ above 99).
/// The count is read again when the list is closed.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    await context.push('/notifications');
    ref.invalidate(unreadCountProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(unreadCountProvider).value ?? 0;
    final bangla = isBangla(context);
    final shown = count > 99 ? '99+' : '$count';
    return SizedBox(
      key: const ValueKey('home-bell'),
      width: 44,
      height: 44,
      child: Stack(clipBehavior: Clip.none, children: [
        CircleIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: count > 0
              ? 'notifications.unreadBell'.tr(namedArgs: {'count': bangla ? bnDigits('$count') : '$count'})
              : 'notifications.bell'.tr(),
          onPressed: () => _open(context, ref),
        ),
        Positioned(
          top: -4,
          right: -4,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: Motion.of(context).fast,
              switchInCurve: MotionTokens.enter,
              switchOutCurve: MotionTokens.exit,
              transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
              child: count <= 0
                  ? const SizedBox.shrink(key: ValueKey('no-badge'))
                  : Container(
                      key: const ValueKey('bell-badge'),
                      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: context.palette.danger, borderRadius: BorderRadius.circular(10)),
                      child: Text(bangla ? bnDigits(shown) : shown,
                          style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700, color: context.palette.onDanger)),
                    ),
            ),
          ),
        ),
      ]),
    );
  }
}

IconData _iconFor(String kind) => switch (kind) {
      'broadcast' => Icons.campaign_outlined,
      'payment_recorded' || 'reminder_due' => Icons.payments_outlined,
      'draw_result' || 'draw_today' || 'draw_cancelled' || 'draw_excluded' || 'date_changed' || 'pot_changed' => Icons.casino_outlined,
      'payout_given' => Icons.account_balance_wallet_outlined,
      'join_request' || 'join_approved' || 'join_rejected' || 'manager_changed' => Icons.group_outlined,
      _ => Icons.notifications_none_rounded,
    };

/// "১৩ ডিসেম্বর, রবিবার · ১৪:৩০" in Asia/Dhaka.
String _stamp(DateTime at, {required bool bangla}) {
  final d = at.toUtc().add(const Duration(hours: 6));
  final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return '${dateLong(DateTime(d.year, d.month, d.day), bangla: bangla)} · ${bangla ? bnDigits(time) : time}';
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key, this.clock = DateTime.now});

  /// Injectable for tests.
  final DateTime Function() clock;

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Asks for the next page when the end is near (also right after a short page that did not fill the screen).
  void _maybeLoadMore() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels >= p.maxScrollExtent - 200) ref.read(notificationsProvider.notifier).loadMore();
  }

  Future<void> _refresh() async {
    ref
      ..invalidate(notificationsProvider)
      ..invalidate(unreadCountProvider);
    try {
      await ref.read(notificationsProvider.future);
    } catch (_) {/* the error state shows it */}
  }

  void _retry() => ref.invalidate(notificationsProvider);

  Future<void> _markAll() async {
    HapticFeedback.selectionClick();
    try {
      await ref.read(notificationsProvider.notifier).markAllRead();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    }
  }

  void _open(AppNotification n) {
    HapticFeedback.selectionClick();
    ref.read(notificationsProvider.notifier).markRead(n);
    final id = n.committeeId;
    if (n.kind == 'broadcast') {
      showAppSheet<void>(context, builder: (_) => _BroadcastSheet(n: n));
    } else if (id != null) {
      context.push(committeeLocation(id, tab: tabForPushKind(n.kind)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(notificationsProvider);
    final serverUnread = ref.watch(unreadCountProvider).value ?? 0;
    final canMarkAll = (list.value?.anyUnread ?? false) || serverUnread > 0;
    final bangla = isBangla(context);

    return Scaffold(
      appBar: AppTopBar(
        title: 'notifications.title'.tr(),
        actions: [
          CircleIconButton(
            icon: Icons.done_all_rounded,
            tooltip: 'notifications.markAll'.tr(),
            onPressed: canMarkAll ? _markAll : null,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: context.palette.primary,
        backgroundColor: context.palette.surface2,
        onRefresh: _refresh,
        // A refresh keeps the 'data' state (and the list as it is) until the new data lands.
        child: StateSwitcher(
          state: list.when(
            data: (s) => s.items.isEmpty ? 'empty' : 'data',
            loading: () => 'loading',
            error: (_, _) => 'error',
          ),
          child: list.when(
            data: (s) => s.items.isEmpty
                ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                    EmptyState(
                      icon: Icons.notifications_none_rounded,
                      title: 'notifications.empty.title'.tr(),
                      body: 'notifications.empty.body'.tr(),
                    ),
                  ])
                : _List(
                    state: s,
                    controller: _scroll,
                    now: widget.clock(),
                    bangla: bangla,
                    onOpen: _open,
                    onLoadMore: () => ref.read(notificationsProvider.notifier).loadMore(),
                    onBuilt: () => WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) _maybeLoadMore();
                    }),
                  ),
            loading: () => const SkeletonList(
              key: ValueKey('notifications-skeleton'),
              blocks: [84, 84, 84, 84, 84],
              padding: EdgeInsets.fromLTRB(20, 8, 20, 20),
            ),
            error: (e, _) => ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              EmptyState(
                icon: Icons.cloud_off,
                title: friendlyError(e),
                action: OutlinedButton(onPressed: _retry, child: Text('notifications.retry'.tr())),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.state,
    required this.controller,
    required this.now,
    required this.bangla,
    required this.onOpen,
    required this.onLoadMore,
    required this.onBuilt,
  });
  final NotificationsState state;
  final ScrollController controller;
  final DateTime now;
  final bool bangla;
  final void Function(AppNotification) onOpen;
  final VoidCallback onLoadMore;
  final VoidCallback onBuilt;

  @override
  Widget build(BuildContext context) {
    onBuilt();
    return StaggerGroup(
      child: ListView(
        controller: controller,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        children: staggered([
          for (final n in state.items) ...[
            _Tile(key: ValueKey(n.id), n: n, now: now, bangla: bangla, onTap: () => onOpen(n)),
            const SizedBox(height: 10),
          ],
          if (state.loadingMore)
            const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Center(child: AppLoader()))
          else if (state.moreFailed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(children: [
                Text('notifications.loadMoreFailed'.tr(), style: TextStyle(color: context.palette.muted)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: onLoadMore, child: Text('notifications.retry'.tr())),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.n, required this.now, required this.bangla, required this.onTap});
  final AppNotification n;
  final DateTime now;
  final bool bangla;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = notificationText(n, bangla: bangla);
    final unread = !n.isRead;
    return SoftCard(
      width: double.infinity,
      onTap: onTap,
      ring: unread ? p.primary.withValues(alpha: 0.45) : null,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: p.surface2, shape: BoxShape.circle),
          child: Icon(_iconFor(n.kind), size: 22, color: unread ? p.primary : p.muted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 15, fontWeight: unread ? FontWeight.w700 : FontWeight.w500)),
            if (text.body.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(text.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: p.muted, height: 1.35)),
            ],
            const SizedBox(height: 6),
            Text(timeAgo(n.createdAt, now, bangla: bangla), style: TextStyle(fontSize: 12, color: p.muted)),
          ]),
        ),
        if (unread)
          Padding(
            padding: const EdgeInsets.only(left: 10, top: 6),
            child: Container(
              key: ValueKey('unread-dot:${n.id}'),
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: p.primary, shape: BoxShape.circle),
            ),
          ),
      ]),
    );
  }
}

/// The whole admin announcement: full title and body, and when it was sent.
class _BroadcastSheet extends StatelessWidget {
  const _BroadcastSheet({required this.n});
  final AppNotification n;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final text = notificationText(n, bangla: bangla);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(text.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(_stamp(n.createdAt, bangla: bangla), style: TextStyle(fontSize: 13, color: p.muted)),
          const SizedBox(height: 14),
          Flexible(
            child: SingleChildScrollView(
              child: Text(text.body, key: const ValueKey('sheet-body'), style: const TextStyle(fontSize: 16, height: 1.5)),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text('notifications.sheet.close'.tr())),
        ]),
      ),
    );
  }
}
