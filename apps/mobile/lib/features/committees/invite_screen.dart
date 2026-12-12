import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../draw/draw_logic.dart' show dhakaToday;
import '../../widgets/common.dart';
import 'committee_models.dart';
import 'providers.dart';

/// Code and QR for inviting members; in setup also the "start committee" button.
class InviteScreen extends ConsumerWidget {
  const InviteScreen({super.key, required this.committeeId});
  final String committeeId;

  void _refreshAfterStart(WidgetRef ref) => ref
    ..invalidate(committeeProvider(committeeId))
    ..invalidate(membersProvider(committeeId))
    ..invalidate(roundsProvider(committeeId))
    ..invalidate(myCommitteesProvider);

  Future<void> _regenerate(BuildContext context, WidgetRef ref) async {
    final ok = await confirmDialog(
      context,
      title: 'manager.invite.regenerateTitle'.tr(),
      body: 'manager.invite.regenerateBody'.tr(),
      confirmLabel: 'manager.invite.regenerateYes'.tr(),
      danger: true,
    );
    if (!ok) return;
    await ref.read(committeeRepositoryProvider).regenerateJoinCode(committeeId);
    ref.invalidate(committeeProvider(committeeId));
  }

  Future<void> _start(BuildContext context, WidgetRef ref, Committee c, int names) async {
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final choice = await showStartCommitteeDialog(
      context,
      title: 'manager.invite.startTitle'.tr(),
      body: 'manager.invite.startBody'.tr(namedArgs: {
        'draws': n(names),
        // A daily committee pays its fixed draw amount; a per-draw one the sum of the instalments.
        'pot': money(c.isDaily ? (c.drawAmount ?? 0) : c.installment * names, bangla: bangla),
      }),
      confirmLabel: 'manager.invite.startYes'.tr(),
      firstDraw: c.firstDrawDate,
      today: dhakaToday(DateTime.now().toUtc()),
    );
    if (choice == null) return;
    await ref.read(committeeRepositoryProvider).startCommittee(committeeId, firstDraw: choice.firstDraw);
    _refreshAfterStart(ref);
    if (!context.mounted) return;
    context.go('/c/$committeeId');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final committee = ref.watch(committeeProvider(committeeId));
    final members = ref.watch(membersProvider(committeeId));
    final err = committee.error ?? members.error;
    Widget body;
    String state;
    if (err != null) {
      state = 'error';
      body = TabError(
        error: err,
        onRetry: () => ref
          ..invalidate(committeeProvider(committeeId))
          ..invalidate(membersProvider(committeeId)),
      );
    } else if (!committee.hasValue || !members.hasValue) {
      state = 'loading';
      body = AppLoader.page;
    } else {
      state = 'data';
      body = _body(context, ref, committee.requireValue, members.requireValue);
    }
    return Scaffold(
      appBar: AppTopBar(title: 'manager.invite.title'.tr()),
      body: SafeArea(child: StateSwitcher(state: state, child: body)),
    );
  }

  Widget _body(BuildContext context, WidgetRef ref, Committee c, List<Member> members) {
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final setup = c.status == CommitteeStatus.setup;
    final names = members.fold<int>(0, (a, m) => a + m.shares.length);
    final code = c.joinCode ?? '';

    return ListView(padding: const EdgeInsets.all(20), children: [
      Text((setup ? 'manager.invite.statusSetup' : 'manager.invite.statusRunning').tr(),
          style: TextStyle(color: context.palette.muted, height: 1.5)),
      const SizedBox(height: 20),
      SectionCard(
        child: Column(children: [
          Text('manager.invite.codeLabel'.tr(), style: TextStyle(color: context.palette.muted)),
          const SizedBox(height: 8),
          SelectableText(code,
              style: TextStyle(
                  fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: 2, color: context.palette.primary)),
          const SizedBox(height: 16),
          if (code.isNotEmpty)
            // The QR stays black on white in both themes so every scanner reads it.
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(12),
              child: QrImageView(
                data: code,
                size: 180,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 16),
      AppButton(
        label: 'manager.invite.share'.tr(),
        onPressed: () => SharePlus.instance
            .share(ShareParams(text: 'manager.invite.shareText'.tr(namedArgs: {'name': c.name, 'code': code})))
            .then((_) {}),
      ),
      const SizedBox(height: 10),
      AppButton(
        primary: false,
        label: 'manager.invite.copy'.tr(),
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: code));
          if (context.mounted) showOk(context, 'manager.invite.copied'.tr());
        },
      ),
      const SizedBox(height: 10),
      AppButton(
        primary: false,
        label: 'manager.invite.regenerate'.tr(),
        onPressed: () => _regenerate(context, ref),
      ),
      if (setup) ...[
        const SizedBox(height: 28),
        Text('members.count'.tr(namedArgs: {'members': n(members.length), 'names': n(names)}),
            textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
        const SizedBox(height: 10),
        AppButton(label: 'manager.invite.start'.tr(), onPressed: () => _start(context, ref, c, names)),
      ],
    ]);
  }
}
