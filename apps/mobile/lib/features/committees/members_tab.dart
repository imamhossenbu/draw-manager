import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';
import 'summary_tab.dart' show NameChip;

class MembersTab extends ConsumerWidget {
  const MembersTab({super.key, required this.committeeId, required this.isManager});
  final String committeeId;
  final bool isManager;

  Future<void> _refresh(WidgetRef ref) async {
    ref
      ..invalidate(membersProvider(committeeId))
      ..invalidate(pendingRequestCountProvider(committeeId));
    try {
      await ref.read(membersProvider(committeeId).future);
    } catch (_) {/* the error state shows it */}
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(committeeId));
    if (members.hasError) return TabError(error: members.error!, onRetry: () => _refresh(ref));
    if (!members.hasValue) return const Center(child: CircularProgressIndicator());

    final list = members.requireValue;
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final names = list.fold<int>(0, (a, m) => a + m.shares.length);
    final pending = isManager ? (ref.watch(pendingRequestCountProvider(committeeId)).value ?? 0) : 0;

    return RefreshableList(onRefresh: () => _refresh(ref), children: [
      if (pending > 0) ...[
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => context.push('/c/$committeeId/requests'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.primary),
            ),
            child: Row(children: [
              Expanded(
                child: Text('members.requests'.tr(namedArgs: {'n': n(pending)}),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              Text('members.view'.tr(), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Text('members.count'.tr(namedArgs: {'members': n(list.length), 'names': n(names)}),
          style: const TextStyle(fontSize: 14, color: AppColors.muted)),
      const SizedBox(height: 8),
      if (list.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('members.empty'.tr()))),
      for (final m in list) ...[
        _MemberTile(
          member: m,
          onTap: isManager ? () => context.push('/c/$committeeId/member/${m.id}') : null,
        ),
        const SizedBox(height: 10),
      ],
      if (isManager)
        OutlinedButton(
          onPressed: () => context.push('/c/$committeeId/add-member'),
          child: Text('members.addOffline'.tr()),
        ),
    ]);
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.member, required this.onTap});
  final Member member;
  final VoidCallback? onTap;

  Widget _tag(String text, Color color) => Container(
        margin: const EdgeInsetsDirectional.only(start: 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 11, color: color)),
      );

  @override
  Widget build(BuildContext context) {
    final name = member.displayName;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: SectionCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.surface2,
            child: Text(name.isEmpty ? '' : name.characters.first,
                style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
                if (member.role == 'manager') _tag('members.manager'.tr(), AppColors.primary),
                if (!member.hasApp) _tag('members.noApp'.tr(), AppColors.warning),
              ]),
              if (member.shares.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final s in member.shares) NameChip(s.label)]),
              ],
            ]),
          ),
          if (onTap != null) const Icon(Icons.chevron_right, color: AppColors.muted),
        ]),
      ),
    );
  }
}
