import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/errors.dart';
import '../../widgets/common.dart';
import '../draw/draw_providers.dart';
import 'committee_models.dart';
import 'providers.dart';

// Per app (provider container), so one flow runs at a time without a global that outlives a scope.
final _running = Expando<bool>();

/// Moves [share] of [owner] to another approved member: pick who, confirm, send. Afterwards the
/// members are reloaded, and the page closes when [owner] has no name left. One flow at a time.
Future<void> transferShare(BuildContext context, WidgetRef ref,
    {required String committeeId, required Member owner, required Share share}) async {
  // Held before any await: the page may be gone by the time the flow ends.
  final container = ref.container;
  if (_running[container] == true) return;
  _running[container] = true;
  try {
    final others = [
      for (final m in ref.read(membersProvider(committeeId)).value ?? const <Member>[])
        if (m.id != owner.id && m.status == MemberStatus.approved) m,
    ];
    final to = await showAppSheet<Member>(context, builder: (_) => _TargetSheet(others: others));
    if (to == null || !context.mounted) return;
    final ok = await confirmDialog(
      context,
      title: 'manager.member.transferConfirmTitle'.tr(),
      body: 'manager.member.transferConfirmBody'.tr(namedArgs: {'label': share.label, 'to': to.displayName}),
      confirmLabel: 'manager.member.transferConfirm'.tr(),
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(drawRepositoryProvider).transferShare(share.id, to.id);
    } catch (e) {
      if (context.mounted) showError(context, friendlyError(e));
      return;
    }
    if (!context.mounted) return;
    showOk(context, 'manager.member.transferred'.tr(namedArgs: {'label': share.label, 'to': to.displayName}));
    ref
      ..invalidate(membersProvider(committeeId))
      ..invalidate(myCommitteesProvider);
    // The server's view decides whether this member still holds any name.
    List<Member> fresh;
    try {
      fresh = await ref.read(membersProvider(committeeId).future);
    } catch (_) {
      return; // the page shows its own error state
    }
    if (!context.mounted) return;
    final left = fresh.where((m) => m.id == owner.id).firstOrNull?.shares ?? const <Share>[];
    if (left.isEmpty && context.canPop()) context.pop();
  } finally {
    _running[container] = false;
  }
}

class _TargetSheet extends StatelessWidget {
  const _TargetSheet({required this.others});
  final List<Member> others;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('manager.member.transferTitle'.tr(),
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.4)),
          const SizedBox(height: 16),
          if (others.isEmpty)
            EmptyState(icon: Icons.group_off_outlined, title: 'manager.member.transferEmpty'.tr())
          else
            for (final m in others) ...[
              OptionCard(
                title: m.displayName,
                leading: UserAvatar(url: m.avatarUrl, name: m.displayName, size: 36),
                selected: false,
                // Only while this sheet is on top, so a double tap answers once.
                onTap: () {
                  if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop(m);
                },
              ),
              const SizedBox(height: 10),
            ],
        ]),
      );
}
