import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'members_tab.dart';
import 'providers.dart';
import 'summary_tab.dart';

/// The screen inside one committee: four tabs for an approved member, a waiting
/// message for a pending one, a friendly "no access" state when the committee is unreadable.
class CommitteeShell extends ConsumerWidget {
  const CommitteeShell({super.key, required this.committeeId});
  final String committeeId;

  void _home(BuildContext context) => context.canPop() ? context.pop() : context.go('/home');

  Widget _page(BuildContext context, {String? title, required Widget body}) => Scaffold(
        appBar: AppBar(title: Text(title ?? '')),
        body: SafeArea(child: body),
      );

  Widget _notFound(BuildContext context, WidgetRef ref) => _page(
        context,
        body: EmptyState(
          icon: Icons.lock_outline,
          title: 'committee.notFoundTitle'.tr(),
          body: 'committee.notFoundBody'.tr(),
          action: OutlinedButton(onPressed: () => _home(context), child: Text('committee.toHome'.tr())),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final committee = ref.watch(committeeProvider(committeeId));
    final mine = ref.watch(myMembershipProvider(committeeId));

    if (committee.hasError || mine.hasError || (mine.hasValue && mine.value == null)) return _notFound(context, ref);
    if (!committee.hasValue || !mine.hasValue) {
      return _page(context, body: const Center(child: CircularProgressIndicator()));
    }
    final c = committee.requireValue;
    final me = mine.requireValue!;

    if (!me.isApproved) {
      final rejected = me.status == MemberStatus.rejected;
      return _page(
        context,
        title: c.name,
        body: EmptyState(
          icon: rejected ? Icons.block : Icons.hourglass_top,
          title: (rejected ? 'committee.rejected' : 'committee.pendingWait').tr(),
          body: rejected ? null : 'committee.pendingWaitBody'.tr(),
        ),
      );
    }

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(c.name),
          actions: [
            if (me.isManager) ...[
              IconButton(
                tooltip: 'committee.invite'.tr(),
                icon: const Icon(Icons.person_add_alt_1_outlined),
                onPressed: () => context.push('/c/$committeeId/invite'),
              ),
              IconButton(
                tooltip: 'committee.settings'.tr(),
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => context.push('/c/$committeeId/settings'),
              ),
            ],
          ],
          bottom: TabBar(tabs: [
            Tab(text: 'committee.tabs.summary'.tr()),
            Tab(text: 'committee.tabs.kisti'.tr()),
            Tab(text: 'committee.tabs.draw'.tr()),
            Tab(text: 'committee.tabs.members'.tr()),
          ]),
        ),
        body: SafeArea(
          child: Column(children: [
            if (c.isBlocked)
              Container(
                width: double.infinity,
                color: AppColors.danger.withValues(alpha: 0.15),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Text('committee.blockedBanner'.tr(),
                    style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
              ),
            Expanded(
              child: TabBarView(children: [
                SummaryTab(committee: c, isManager: me.isManager),
                const _ComingSoon(),
                const _ComingSoon(),
                MembersTab(committeeId: committeeId, isManager: me.isManager),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon();

  @override
  Widget build(BuildContext context) =>
      EmptyState(icon: Icons.hourglass_empty, title: 'committee.comingSoon'.tr());
}
