import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../draw/draw_tab.dart';
import '../kisti/kisti_tab.dart';
import 'committee_models.dart';
import 'members_tab.dart';
import 'providers.dart';
import 'summary_tab.dart';

/// Tabs a committee link can open with `?tab=`; the rest open on the summary (0).
const _tabQuery = {1: 'kisti', 2: 'draw'};

/// `?tab=kisti` -> 1, `?tab=draw` -> 2, anything else -> 0.
int committeeTabFromQuery(String? tab) =>
    _tabQuery.entries.firstWhere((e) => e.value == tab, orElse: () => const MapEntry(0, '')).key;

/// `/c/<id>`, with `?tab=kisti|draw` for those tabs.
String committeeLocation(String id, {int tab = 0}) {
  final q = _tabQuery[tab];
  return q == null ? '/c/$id' : '/c/$id?tab=$q';
}

/// The screen inside one committee: four tabs for an approved member, a waiting message for a
/// pending one, a declined message for a rejected one, "no access" when the committee is
/// unreadable, and a retry for a network (or any other) error.
class CommitteeShell extends ConsumerWidget {
  const CommitteeShell({super.key, required this.committeeId, this.initialTab = 0});
  final String committeeId;

  /// The tab the tabs open on (a push or link can ask for one).
  final int initialTab;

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

  static bool _isNotFound(Object? e) => e is AppException && e.code == 'NOT_FOUND';

  /// Network or other failure: say what went wrong and offer a retry (never "not found").
  Widget _error(BuildContext context, WidgetRef ref, Object error) => _page(
        context,
        body: TabError(
          error: error,
          onRetry: () {
            ref.invalidate(committeeProvider(committeeId));
            ref.invalidate(myMembershipProvider(committeeId));
          },
        ),
      );

  (String, Widget) _build(
      BuildContext context, WidgetRef ref, AsyncValue<Committee> committee, AsyncValue<MyMembership?> mine) {
    // My own row decides first: it stays readable after a rejection, while RLS hides the committee.
    // A value (even a stale one beside a refresh error) always wins over the error.
    if (!mine.hasValue) {
      if (mine.hasError) {
        return _isNotFound(mine.error)
            ? ('notFound', _notFound(context, ref))
            : ('error', _error(context, ref, mine.error!));
      }
      return ('loading', _page(context, body: AppLoader.page));
    }
    final me = mine.value;
    if (me == null || me.status == MemberStatus.removed) return ('notFound', _notFound(context, ref));

    if (me.status == MemberStatus.rejected) {
      return ('rejected', _page(
        context,
        title: committee.hasValue ? committee.value!.name : null,
        body: EmptyState(
          icon: Icons.block,
          title: 'committee.rejected'.tr(),
          body: 'committee.rejectedBody'.tr(),
          action: OutlinedButton(onPressed: () => _home(context), child: Text('committee.toHome'.tr())),
        ),
      ));
    }

    if (!committee.hasValue) {
      if (committee.hasError) {
        return _isNotFound(committee.error)
            ? ('notFound', _notFound(context, ref))
            : ('error', _error(context, ref, committee.error!));
      }
      return ('loading', _page(context, body: AppLoader.page));
    }
    final c = committee.requireValue;

    if (!me.isApproved) {
      return ('waiting', _page(
        context,
        title: c.name,
        body: EmptyState(
          icon: Icons.hourglass_top,
          title: 'committee.pendingWait'.tr(),
          body: 'committee.pendingWaitBody'.tr(),
        ),
      ));
    }

    // The pill indicator slides (position and width) and the content slides by direction,
    // both on the TabController's animation.
    return ('tabs', DefaultTabController(
      // A link to another tab while this screen is open opens that tab.
      key: ValueKey(initialTab),
      length: 4,
      initialIndex: initialTab.clamp(0, 3),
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
                KistiTab(committee: c, isManager: me.isManager),
                DrawTab(committee: c, isManager: me.isManager),
                MembersTab(committeeId: committeeId, isManager: me.isManager),
              ]),
            ),
          ]),
        ),
      ),
    ));
  }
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
