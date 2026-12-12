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
import '../session/session_controller.dart';
import 'providers.dart';
import 'share_transfer.dart';

/// Manager's view of one member: phone, names (rename; in setup add/remove) and removing the member.
/// Once the committee runs, each name can be transferred to another member. Password reset comes later.
class MemberDetailScreen extends ConsumerWidget {
  const MemberDetailScreen({super.key, required this.committeeId, required this.memberId});
  final String committeeId;
  final String memberId;

  void _changed(WidgetRef ref) => ref
    ..invalidate(membersProvider(committeeId))
    ..invalidate(myCommitteesProvider);

  Future<String?> _askLabel(BuildContext context, String current) => promptDialog(
        context,
        title: 'manager.member.renameTitle'.tr(),
        initial: current,
        confirmLabel: 'common.save'.tr(),
        hint: 'hints.shareLabel'.tr(),
      );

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
    // Transfer is the manager's, and not while the committee is blocked.
    final canTransfer = ref.watch(myMembershipProvider(committeeId)).value?.isManager == true &&
        committee.value?.isBlocked == false;

    Widget body;
    String state;
    final err = members.error ?? committee.error;
    if (err != null) {
      state = 'error';
      body = TabError(
        error: err,
        onRetry: () => ref
          ..invalidate(membersProvider(committeeId))
          ..invalidate(committeeProvider(committeeId)),
      );
    } else if (!members.hasValue || !committee.hasValue) {
      state = 'loading';
      body = AppLoader.page;
    } else {
      final m = members.requireValue.where((x) => x.id == memberId).firstOrNull;
      state = m == null ? 'gone' : 'data';
      body = m == null
          ? EmptyState(icon: Icons.person_off_outlined, title: 'manager.member.gone'.tr())
          : _body(context, ref, m, committee.requireValue.status == CommitteeStatus.setup, phone, canTransfer);
    }
    return Scaffold(
      appBar: AppTopBar(title: members.value?.where((x) => x.id == memberId).firstOrNull?.displayName),
      body: SafeArea(child: StateSwitcher(state: state, child: body)),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Member m, bool setup, String? phone, bool canTransfer) {
    final bangla = isBangla(context);
    final repo = ref.read(committeeRepositoryProvider);
    // The manager looking at their own row: no "call" button for calling yourself.
    final isMe = m.userId != null && m.userId == ref.watch(myProfileProvider)?.id;
    return ListView(padding: const EdgeInsets.all(20), children: [
      SectionCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.displayName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          if (!m.hasApp) ...[
            const SizedBox(height: 4),
            Text('members.noApp'.tr(), style: TextStyle(color: context.palette.warning, fontSize: 12)),
          ],
          if (phone != null) ...[
            const SizedBox(height: 4),
            Text(displayPhone(phone, bangla: bangla), style: TextStyle(color: context.palette.muted)),
            if (!isMe) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.call_outlined),
                label: Text('manager.member.call'.tr()),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
              ),
            ],
          ] else ...[
            const SizedBox(height: 4),
            Text('manager.member.noPhone'.tr(), style: TextStyle(color: context.palette.muted)),
          ],
        ]),
      ),
      const SizedBox(height: 20),
      FieldLabel('manager.member.names'.tr()),
      const SizedBox(height: 8),
      if (m.shares.isEmpty) Text('manager.member.noNames'.tr(), style: TextStyle(color: context.palette.muted)),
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
            if (!setup && canTransfer)
              TextButton(
                onPressed: () => transferShare(context, ref, committeeId: committeeId, owner: m, share: s),
                child: Text('manager.member.transfer'.tr()),
              ),
            if (setup)
              IconButton(
                tooltip: 'manager.member.remove'.tr(),
                icon: Icon(Icons.delete_outline, color: context.palette.danger),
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
          child: Text('manager.member.runningNote'.tr(), style: TextStyle(color: context.palette.muted, height: 1.5)),
        ),
    ]);
  }
}
