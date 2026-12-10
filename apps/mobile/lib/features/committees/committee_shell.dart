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

  Widget _circleAction({required String tooltip, required IconData icon, required VoidCallback onPressed}) =>
      Center(
        child: Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(color: AppColors.surface2, shape: BoxShape.circle),
          child: IconButton(
            tooltip: tooltip,
            padding: EdgeInsets.zero,
            icon: Icon(icon, size: 20, color: AppColors.text),
            onPressed: onPressed,
          ),
        ),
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
          backgroundColor: AppColors.bg,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          automaticallyImplyLeading: false,
          titleSpacing: 0,
          leading: IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.chevron_left, size: 20, color: AppColors.text),
            onPressed: () => _home(context),
          ),
          title: Text(c.name,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.text)),
          actions: [
            if (me.isManager) ...[
              _circleAction(
                tooltip: 'committee.invite'.tr(),
                icon: Icons.person_add_alt_1_outlined,
                onPressed: () => context.push('/c/$committeeId/invite'),
              ),
              const SizedBox(width: 8),
              _circleAction(
                tooltip: 'committee.settings'.tr(),
                icon: Icons.settings_outlined,
                onPressed: () => context.push('/c/$committeeId/settings'),
              ),
            ],
            const SizedBox(width: 16),
          ],
        ),
        body: SafeArea(
          child: Column(children: [
            const _PillTabs(),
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

/// Pill segmented control bound to the surrounding DefaultTabController.
class _PillTabs extends StatelessWidget {
  const _PillTabs();

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(22)),
        child: TabBar(
          indicator: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(18)),
          indicatorSize: TabBarIndicatorSize.tab,
          indicatorPadding: const EdgeInsets.symmetric(horizontal: 2),
          dividerColor: Colors.transparent,
          dividerHeight: 0,
          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
          labelColor: AppColors.onPrimary,
          unselectedLabelColor: AppColors.muted,
          labelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          unselectedLabelStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w400),
          splashBorderRadius: BorderRadius.circular(18),
          overlayColor: const WidgetStatePropertyAll(Colors.transparent),
          tabs: [
            Tab(height: 44, text: 'committee.tabs.summary'.tr()),
            Tab(height: 44, text: 'committee.tabs.kisti'.tr()),
            Tab(height: 44, text: 'committee.tabs.draw'.tr()),
            Tab(height: 44, text: 'committee.tabs.members'.tr()),
          ],
        ),
      );
}
