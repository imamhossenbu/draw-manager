import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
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
      ..invalidate(roundsProvider(id));
    try {
      await Future.wait([ref.read(membersProvider(id).future), ref.read(roundsProvider(id).future)]);
    } catch (_) {/* the error state shows it */}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = committee.id;
    final members = ref.watch(membersProvider(id));
    final rounds = ref.watch(roundsProvider(id));
    final err = members.error ?? rounds.error;
    if (err != null) return TabError(error: err, onRetry: () => _refresh(ref));
    if (!members.hasValue || !rounds.hasValue) return const Center(child: CircularProgressIndicator());

    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final myId = ref.watch(sessionProvider).profile?.id ?? '';
    final d = SummaryData.from(committee, members.requireValue, rounds.requireValue, myId);

    Widget stat(String labelKey, String value, {String? note}) => Expanded(
          child: SectionCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(labelKey.tr(), style: const TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 4),
              Text(value, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.primary)),
              if (note != null) Text(note, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        );

    return RefreshableList(onRefresh: () => _refresh(ref), children: [
      if (isManager && committee.status == CommitteeStatus.setup) ...[
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/c/$id/invite'),
          child: SectionCard(
            child: Row(children: [
              const Icon(Icons.person_add_alt_1_outlined, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('summary.inviteTitle'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text('summary.inviteBody'.tr(), style: const TextStyle(fontSize: 13, color: AppColors.muted, height: 1.4)),
                ]),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        stat('summary.perInstallment', money(d.installment, bangla: bangla)),
        const SizedBox(width: 12),
        stat('summary.perDraw', money(d.pot, bangla: bangla), note: d.potEstimated ? 'summary.potEstimate'.tr() : null),
      ]),
      const SizedBox(height: 12),
      SectionCard(
        child: Row(children: [
          Expanded(child: Text('summary.nextDraw'.tr(), style: const TextStyle(fontSize: 14, color: AppColors.muted))),
          Text(d.nextDate == null ? 'summary.noDate'.tr() : dateLong(d.nextDate!, bangla: bangla),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ]),
      ),
      if (d.totalRounds > 0) ...[
        const SizedBox(height: 12),
        SectionCard(
          child: Text('summary.progress'.tr(namedArgs: {'n': n(d.drawnCount), 'total': n(d.totalRounds)}),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ),
      ],
      const SizedBox(height: 12),
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('summary.myNames'.tr(), style: const TextStyle(fontSize: 14, color: AppColors.muted)),
          const SizedBox(height: 8),
          if (d.myShares.isEmpty)
            Text('summary.noNames'.tr(), style: const TextStyle(color: AppColors.muted))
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
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(label, style: const TextStyle(fontSize: 13)),
      );
}
