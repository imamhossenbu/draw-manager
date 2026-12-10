import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/fmt.dart';
import '../../core/surfaces.dart';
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
    return StateSwitcher(
      state: members.hasError ? 'error' : (members.hasValue ? 'data' : 'loading'),
      child: members.hasError
          ? TabError(error: members.error!, onRetry: () => _refresh(ref))
          : members.hasValue
              ? _content(context, ref, members.requireValue)
              : const SkeletonList(blocks: [20, 64, 64, 64, 64]),
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, List<Member> list) {
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final names = list.fold<int>(0, (a, m) => a + m.shares.length);
    final pending = isManager ? (ref.watch(pendingRequestCountProvider(committeeId)).value ?? 0) : 0;

    return RefreshableList(stagger: true, onRefresh: () => _refresh(ref), children: [
      if (pending > 0) ...[
        SoftCard(
          onTap: () => context.push('/c/$committeeId/requests'),
          ring: context.palette.primary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(children: [
            Expanded(
              child: Text('members.requests'.tr(namedArgs: {'n': n(pending)}),
                  style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Text('members.view'.tr(), style: TextStyle(color: context.palette.primary, fontWeight: FontWeight.w700)),
          ]),
        ),
        const SizedBox(height: 12),
      ],
      Text('members.count'.tr(namedArgs: {'members': n(list.length), 'names': n(names)}),
          style: TextStyle(fontSize: 14, color: context.palette.muted)),
      const SizedBox(height: 8),
      if (list.isEmpty) Padding(padding: const EdgeInsets.all(24), child: Center(child: Text('members.empty'.tr()))),
      for (final m in list) ...[
        _MemberTile(
          key: ValueKey(m.id),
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
  const _MemberTile({super.key, required this.member, required this.onTap});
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
    return SectionCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: context.palette.surface2,
          child: Text(name.isEmpty ? '' : name.characters.first,
              style: TextStyle(color: context.palette.primary, fontWeight: FontWeight.w700)),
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
              if (member.role == 'manager') _tag('members.manager'.tr(), context.palette.primary),
              if (!member.hasApp) _tag('members.noApp'.tr(), context.palette.warning),
            ]),
            if (member.shares.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [for (final s in member.shares) NameChip(s.label)]),
            ],
          ]),
        ),
        if (onTap != null) Icon(Icons.chevron_right, color: context.palette.muted),
      ]),
    );
  }
}
