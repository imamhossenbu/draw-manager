import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

/// Manager's view of one member: phone, names (rename; in setup add/remove) and removing the member.
/// Name transfer and password reset come in later steps.
class MemberDetailScreen extends ConsumerWidget {
  const MemberDetailScreen({super.key, required this.committeeId, required this.memberId});
  final String committeeId;
  final String memberId;

  void _changed(WidgetRef ref) => ref
    ..invalidate(membersProvider(committeeId))
    ..invalidate(myCommitteesProvider);

  Future<String?> _askLabel(BuildContext context, String current) {
    final ctl = TextEditingController(text: current);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('manager.member.renameTitle'.tr()),
        content: TextField(controller: ctl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text('common.cancel'.tr())),
          TextButton(onPressed: () => Navigator.of(ctx).pop(ctl.text), child: Text('common.save'.tr())),
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, Share s) async {
    final label = await _askLabel(context, s.label);
    if (label == null || label.trim().isEmpty || label.trim() == s.label) return;
    try {
      await ref.read(committeeRepositoryProvider).renameShare(s.id, label);
      _changed(ref);
    } catch (e) {
      if (context.mounted) showError(context, friendlyError(e));
    }
  }

  Future<void> _removeShare(BuildContext context, WidgetRef ref, Share s) async {
    final ok = await confirmDialog(context,
        title: 'manager.member.removeShareTitle'.tr(namedArgs: {'label': s.label}),
        confirmLabel: 'manager.member.remove'.tr(),
        danger: true);
    if (!ok) return;
    try {
      await ref.read(committeeRepositoryProvider).removeShare(s.id);
      _changed(ref);
    } catch (e) {
      if (context.mounted) showError(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final members = ref.watch(membersProvider(committeeId));
    final committee = ref.watch(committeeProvider(committeeId));
    // The phone is a bonus: if the contacts call fails the rest of the screen still works.
    final phone = ref.watch(memberContactsProvider(committeeId)).value?[memberId];

    Widget body;
    final err = members.error ?? committee.error;
    if (err != null) {
      body = TabError(
        error: err,
        onRetry: () => ref
          ..invalidate(membersProvider(committeeId))
          ..invalidate(committeeProvider(committeeId)),
      );
    } else if (!members.hasValue || !committee.hasValue) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final m = members.requireValue.where((x) => x.id == memberId).firstOrNull;
      body = m == null
          ? EmptyState(icon: Icons.person_off_outlined, title: 'manager.member.gone'.tr())
          : _body(context, ref, m, committee.requireValue.status == CommitteeStatus.setup, phone);
    }
    return Scaffold(
      appBar: AppBar(title: Text(members.value?.where((x) => x.id == memberId).firstOrNull?.displayName ?? '')),
      body: SafeArea(child: body),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Member m, bool setup, String? phone) {
    final bangla = isBangla(context);
    final repo = ref.read(committeeRepositoryProvider);
    return ListView(padding: const EdgeInsets.all(20), children: [
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          if (!m.hasApp) ...[
            const SizedBox(height: 4),
            Text('members.noApp'.tr(), style: const TextStyle(color: AppColors.warning, fontSize: 12)),
          ],
          if (phone != null) ...[
            const SizedBox(height: 4),
            Text(displayPhone(phone, bangla: bangla), style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.call_outlined),
              label: Text('manager.member.call'.tr()),
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
            ),
          ] else ...[
            const SizedBox(height: 4),
            Text('manager.member.noPhone'.tr(), style: const TextStyle(color: AppColors.muted)),
          ],
        ]),
      ),
      const SizedBox(height: 20),
      Text('manager.member.names'.tr(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      if (m.shares.isEmpty) Text('manager.member.noNames'.tr(), style: const TextStyle(color: AppColors.muted)),
      for (final s in m.shares) ...[
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Expanded(child: Text(s.label, style: const TextStyle(fontSize: 16))),
            IconButton(
              tooltip: 'manager.member.rename'.tr(),
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _rename(context, ref, s),
            ),
            if (setup)
              IconButton(
                tooltip: 'manager.member.remove'.tr(),
                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
                onPressed: () => _removeShare(context, ref, s),
              ),
          ]),
        ),
        const SizedBox(height: 8),
      ],
      if (setup) ...[
        const SizedBox(height: 4),
        AppButton(
          primary: false,
          label: 'manager.member.addName'.tr(),
          onPressed: () async {
            await repo.addShares(m.id, 1);
            _changed(ref);
          },
        ),
        if (m.role != 'manager') ...[
          const SizedBox(height: 24),
          AppButton(
            primary: false,
            label: 'manager.member.removeMember'.tr(),
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'manager.member.removeMemberTitle'.tr(namedArgs: {'name': m.displayName}),
                  body: 'manager.member.removeMemberBody'.tr(),
                  confirmLabel: 'manager.member.remove'.tr(),
                  danger: true);
              if (!ok) return;
              await repo.removeMember(m.id);
              _changed(ref);
              if (context.mounted) context.pop();
            },
          ),
        ],
      ] else
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text('manager.member.runningNote'.tr(), style: const TextStyle(color: AppColors.muted, height: 1.5)),
        ),
    ]);
  }
}
