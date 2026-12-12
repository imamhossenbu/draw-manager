import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../draw/draw_providers.dart';
import '../draw/round_progress.dart';
import '../session/session_controller.dart';
import 'committee_models.dart';
import 'providers.dart';

class SummaryTab extends ConsumerWidget {
  const SummaryTab({super.key, required this.committee, required this.isManager});
  final Committee committee;
  final bool isManager;

  Future<void> _refresh(WidgetRef ref) async {
    final id = committee.id;
    ref
      ..invalidate(committeeProvider(id))
      ..invalidate(membersProvider(id))
      ..invalidate(roundsProvider(id))
      ..invalidate(roundCollectedProvider);
    try {
      await Future.wait([ref.read(membersProvider(id).future), ref.read(roundsProvider(id).future)]);
    } catch (_) {/* the error state shows it */}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(committee.id));
    final rounds = ref.watch(roundsProvider(committee.id));
    final err = members.error ?? rounds.error;
    final loading = !members.hasValue || !rounds.hasValue;
    return StateSwitcher(
      state: err != null ? 'error' : (loading ? 'loading' : 'data'),
      child: err != null
          ? TabError(error: err, onRetry: () => _refresh(ref))
          : loading
              ? const SkeletonList(blocks: [96, 56, 56, 90])
              : _content(context, ref, members.requireValue, rounds.requireValue),
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, List<Member> memberList, List<RoundLite> roundList) {
    final id = committee.id;

    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final myId = ref.watch(sessionProvider).profile?.id ?? '';
    final d = SummaryData.from(committee, memberList, roundList, myId);

    final valueStyle = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: context.palette.primary);
    // [taka] null: nothing to count yet (a dash instead of "০ ৳").
    Widget stat(String labelKey, int? taka, {String? note}) => Expanded(
          child: SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(labelKey.tr(), style: TextStyle(fontSize: 13, color: context.palette.muted)),
              const SizedBox(height: 4),
              if (taka == null)
                Text('–', style: valueStyle)
              else
                CountUp(value: taka, builder: (_, v) => Text(money(v, bangla: bangla), style: valueStyle)),
              if (note != null) Text(note, style: TextStyle(fontSize: 12, color: context.palette.muted)),
            ]),
          ),
        );

    return RefreshableList(stagger: true, onRefresh: () => _refresh(ref), children: [
      if (isManager && committee.status == CommitteeStatus.setup) ...[
        SectionCard(
          onTap: () => context.push('/c/$id/invite'),
          child: Row(children: [
            Icon(Icons.person_add_alt_1_outlined, color: context.palette.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('summary.inviteTitle'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                Text('summary.inviteBody'.tr(), style: TextStyle(fontSize: 13, color: context.palette.muted, height: 1.4)),
                ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
      ],
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        stat(committee.isDaily ? 'summary.perDayInstallment' : 'summary.perInstallment', d.installment),
        const SizedBox(width: 12),
        // Setup with no names yet: the pot is unknown, not zero.
        if (d.potEstimated && d.pot == 0)
          stat('summary.perDraw', null, note: 'summary.potNoShares'.tr())
        else
          stat('summary.perDraw', d.pot, note: d.potEstimated ? 'summary.potEstimate'.tr() : null),
      ]),
      // Daily: what the next draw has gathered against its pot.
      if (committee.isDaily && committee.status == CommitteeStatus.running && d.nextRound != null) ...[
        const SizedBox(height: 12),
        SectionCard(child: RoundProgress(key: ValueKey('summary-progress-${d.nextRound!.id}'), roundId: d.nextRound!.id)),
      ],
      const SizedBox(height: 12),
      SectionCard(
        child: Row(children: [
          Expanded(child: Text('summary.nextDraw'.tr(), style: TextStyle(fontSize: 14, color: context.palette.muted))),
          Text(d.nextDate == null ? 'summary.noDate'.tr() : dateLong(d.nextDate!, bangla: bangla),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
      ),
      if (d.totalRounds > 0) ...[
        const SizedBox(height: 12),
        SectionCard(
          child: CountUp(
            value: d.drawnCount,
            builder: (_, v) => Text('summary.progress'.tr(namedArgs: {'n': n(v), 'total': n(d.totalRounds)}),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ),
        ),
      ],
      const SizedBox(height: 12),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('summary.myNames'.tr(), style: TextStyle(fontSize: 14, color: context.palette.muted)),
          const SizedBox(height: 8),
          if (d.myShares.isEmpty)
            Text('summary.noNames'.tr(), style: TextStyle(color: context.palette.muted))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [for (final s in d.myShares) NameChip(s.label)]),
        ]),
      ),
    ]);
  }
}

/// A share label pill.
class NameChip extends StatelessWidget {
  const NameChip(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => InsetBox(
        radius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(label, style: const TextStyle(fontSize: 13)),
      );
}
