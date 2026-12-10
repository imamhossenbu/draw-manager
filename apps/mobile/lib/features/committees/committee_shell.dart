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
        appBar: AppTopBar(title: title, onBack: () => _home(context)),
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
    final (state, page) = _build(context, ref, committee, mine);
    // Loading -> tabs / waiting / no access cross-fade instead of swapping at once.
    return StateSwitcher(state: state, child: page);
  }

  (String, Widget) _build(
      BuildContext context, WidgetRef ref, AsyncValue<Committee> committee, AsyncValue<MyMembership?> mine) {
    if (committee.hasError || mine.hasError || (mine.hasValue && mine.value == null)) {
      return ('notFound', _notFound(context, ref));
    }
    if (!committee.hasValue || !mine.hasValue) {
      return ('loading', _page(context, body: AppLoader.page));
    }
    final c = committee.requireValue;
    final me = mine.requireValue!;

    if (!me.isApproved) {
      final rejected = me.status == MemberStatus.rejected;
      return ('waiting', _page(
        context,
        title: c.name,
        body: EmptyState(
          icon: rejected ? Icons.block : Icons.hourglass_top,
          title: (rejected ? 'committee.rejected' : 'committee.pendingWait').tr(),
          body: rejected ? null : 'committee.pendingWaitBody'.tr(),
        ),
      ));
    }

    // The pill indicator slides (position and width) and the content slides by direction,
    // both on the TabController's animation.
    return ('tabs', DefaultTabController(
      length: 4,
      animationDuration: Motion.of(context).normal,
      child: Scaffold(
        appBar: AppTopBar(
          title: c.name,
          onBack: () => _home(context),
          actions: [
            if (me.isManager) ...[
              CircleIconButton(
                tooltip: 'committee.invite'.tr(),
                icon: Icons.person_add_alt_1_outlined,
                onPressed: () => context.push('/c/$committeeId/invite'),
              ),
              CircleIconButton(
                tooltip: 'committee.settings'.tr(),
                icon: Icons.settings_outlined,
                onPressed: () => context.push('/c/$committeeId/settings'),
              ),
            ],
          ],
        ),
        body: SafeArea(
          child: Column(children: [
            const _PillTabs(),
            if (c.isBlocked)
              Container(
                width: double.infinity,
                color: context.palette.danger.withValues(alpha: 0.15),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                child: Text('committee.blockedBanner'.tr(),
                    style: TextStyle(color: context.palette.danger, fontWeight: FontWeight.w600)),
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
    ));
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
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: InsetBox(
          radius: 22,
          padding: const EdgeInsets.all(4),
          child: TabBar(
            indicator: BoxDecoration(color: context.palette.primary, borderRadius: BorderRadius.circular(18)),
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorPadding: const EdgeInsets.symmetric(horizontal: 2),
            dividerColor: Colors.transparent,
            dividerHeight: 0,
            labelPadding: const EdgeInsets.symmetric(horizontal: 2),
            labelColor: context.palette.onPrimary,
            unselectedLabelColor: context.palette.muted,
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
        ),
      );
}
