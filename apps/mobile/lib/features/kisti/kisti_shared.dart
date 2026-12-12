import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../draw/draw_logic.dart' show dhakaToday;
import 'kisti_models.dart';
import 'kisti_providers.dart';
import 'kisti_repository.dart';
import 'payment_sheet.dart';

/// The write flows of a kisti list (per draw or one day): one flow at a time, the ticked names
/// and the bulk write's spinner, change and delete. The list supplies [written] (what to read
/// again after a write) and may override [kistiToday].
mixin KistiWriteFlows<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  /// The ticked share ids.
  final selectedShares = <String>{};

  /// True while a sheet or write runs, so a double tap opens one sheet.
  bool _working = false;

  /// True while the bulk write is with the server (the bar's button spins).
  bool saving = false;

  KistiRepository get kistiRepo => ref.read(kistiRepositoryProvider);

  /// "Today" in Dhaka, the payment form's default date.
  DateTime kistiToday() => dhakaToday(DateTime.now().toUtc());

  /// Reads again what a write changed.
  void written();

  String kistiN(int v) => isBangla(context) ? bnDigits('$v') : '$v';

  /// Runs one flow at a time; a server error shows as a toast.
  Future<void> guarded(Future<void> Function() flow) async {
    if (_working) return;
    _working = true;
    try {
      await flow();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      _working = false;
    }
  }

  /// The bulk form (date and method), then [write]; the toast shows the server's count, as names
  /// someone else recorded meanwhile are skipped.
  Future<void> recordSelectedFlow(List<String> shareIds, Future<int> Function(PaymentForm form) write) =>
      guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.bulk'.tr(namedArgs: {'n': kistiN(shareIds.length)}),
          withDetails: false,
          today: kistiToday(),
        );
        if (form == null || !mounted) return;
        setState(() => saving = true);
        try {
          final count = await write(form);
          written();
          if (!mounted) return;
          setState(selectedShares.clear);
          showOk(context, 'kisti.bulkDone'.tr(namedArgs: {'n': kistiN(count)}));
        } finally {
          if (mounted) setState(() => saving = false);
        }
      });

  /// The full form for one name, then [write].
  Future<void> recordOneFlow(String shareId, String label, Future<void> Function(PaymentForm form) write) =>
      guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.record'.tr(namedArgs: {'label': label}),
          today: kistiToday(),
        );
        if (form == null || !mounted) return;
        await write(form);
        written();
        if (mounted) setState(() => selectedShares.remove(shareId));
      });

  Future<void> editPayment(PaymentInfo pay, String label) => guarded(() async {
    final form = await showPaymentSheet(
      context,
      title: 'kisti.sheet.edit'.tr(namedArgs: {'label': label}),
      existing: pay,
      today: kistiToday(),
    );
    if (form == null || !mounted) return;
    await kistiRepo.updatePayment(
      paymentId: pay.id,
      paidOn: form.paidOn,
      method: form.method,
      txn: form.txn,
      note: form.note,
    );
    written();
  });

  Future<void> deletePayment(PaymentInfo pay, String label) => guarded(() async {
    final ok = await confirmDialog(
      context,
      title: 'kisti.deleteTitle'.tr(namedArgs: {'label': label}),
      body: 'kisti.deleteBody'.tr(),
      confirmLabel: 'kisti.delete'.tr(),
      danger: true,
    );
    if (!ok || !mounted) return;
    await kistiRepo.deletePayment(pay.id);
    written();
  });

  /// The "select all due" / "clear" row above the names (manager, something due), else a gap.
  List<Widget> selectionHeader({required bool manage, required List<String> dueIds}) => manage && dueIds.isNotEmpty
      ? [
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (dueIds.any(selectedShares.contains))
                KistiTextAction(label: 'kisti.clearSelection'.tr(), onTap: () => setState(selectedShares.clear)),
              if (!dueIds.every(selectedShares.contains)) ...[
                const SizedBox(width: 8),
                KistiTextAction(
                  label: 'kisti.selectAll'.tr(),
                  onTap: () => setState(() => selectedShares.addAll(dueIds)),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
        ]
      : const [SizedBox(height: 14)];

  /// The "all of this member's names" tick for [shareId] when it is the first of two or more due
  /// names of its member in [groups] (from [dueByFirstOfMember]).
  Widget? memberAllToggle(Map<String, List<String>> groups, String shareId) {
    final ids = groups[shareId];
    if (ids == null) return null;
    return ToggleRow(
      label: 'kisti.selectMember'.tr(),
      value: ids.every(selectedShares.contains),
      onChanged: (v) => setState(() => v ? selectedShares.addAll(ids) : selectedShares.removeAll(ids)),
    );
  }

  /// Sticks under the list while due names are ticked ([selected]); slides in and out.
  Widget selectionBar(List<String> selected, VoidCallback onRecord) {
    final m = Motion.of(context);
    return AnimatedSwitcher(
      duration: m.normal,
      reverseDuration: m.fast,
      switchInCurve: MotionTokens.enter,
      switchOutCurve: MotionTokens.exit,
      transitionBuilder: (child, anim) => SizeTransition(
        sizeFactor: anim,
        alignment: Alignment.topCenter,
        child: FadeTransition(opacity: anim, child: child),
      ),
      child: selected.isEmpty
          ? const SizedBox(key: ValueKey('no-bar'), width: double.infinity)
          : KistiActionBar(
              key: const ValueKey('bar'),
              label: 'kisti.recordN'.tr(namedArgs: {'n': kistiN(selected.length)}),
              busy: saving,
              onRecord: onRecord,
            ),
    );
  }
}

/// Each member's due names in list order, keyed by the first of them; only members with two or
/// more due names (they get the "all" tick).
Map<String, List<String>> dueByFirstOfMember(Iterable<({String shareId, String memberId, bool paid})> rows) {
  final byMember = <String, List<String>>{};
  for (final r in rows) {
    if (!r.paid) (byMember[r.memberId] ??= []).add(r.shareId);
  }
  return {
    for (final ids in byMember.values)
      if (ids.length > 1) ids.first: ids,
  };
}

/// A small primary text action (select all / clear).
class KistiTextAction extends StatelessWidget {
  const KistiTextAction({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    radius: 16,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Text(
        label,
        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.palette.primary),
      ),
    ),
  );
}

/// Sticks under the list while names are selected: one button records them all. It spins
/// (and ignores taps) while [busy].
class KistiActionBar extends StatelessWidget {
  const KistiActionBar({super.key, required this.label, required this.busy, required this.onRecord});
  final String label;
  final bool busy;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: SoftCard(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      child: SafeArea(
        top: false,
        child: FilledButton(
          onPressed: busy ? null : onRecord,
          child: busy ? AppLoader(size: 22, stroke: 2.6, color: context.palette.primary) : Text(label),
        ),
      ),
    ),
  );
}

/// One name in a kisti list: label (with "mine"), owner, an optional [detail] line, the
/// paid/due chip and, for a manager, the tick and "+".
class KistiNameRow extends StatelessWidget {
  const KistiNameRow({
    super.key,
    required this.shareId,
    required this.label,
    required this.paid,
    required this.payment,
    required this.owner,
    required this.mine,
    required this.onTap,
    this.selected,
    this.onTick,
    this.memberAll,
    this.onAdd,
    this.onChipTap,
    this.detail,
  });
  final String shareId;
  final String label;
  final bool paid;
  final PaymentInfo? payment;
  final String? owner;
  final bool mine;
  final VoidCallback? onTap;

  /// Non-null when the row can be selected (a due name, for a manager).
  final bool? selected;

  /// When set, the tick is its own button (the row's tap does something else).
  final VoidCallback? onTick;

  /// The "all of this member's names" tick, on the member's first due row.
  final Widget? memberAll;

  /// Opens the full record sheet for this name.
  final VoidCallback? onAdd;

  /// When set, the chip is its own button.
  final VoidCallback? onChipTap;

  /// A line under the owner (a daily name's paid days).
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final pay = payment;
    final chipText = !paid
        ? 'kisti.due'.tr()
        : pay == null
        ? 'kisti.paid'.tr()
        : ['kisti.paid'.tr(), dateShort(pay.paidOn, bangla: bangla), pay.method.labelKey.tr()].join(' · ');
    final tone = paid ? p.primary : p.danger;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(
        chipText,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tone),
      ),
    );

    return SoftCard(
      width: double.infinity,
      onTap: onTap,
      animate: true,
      ring: selected == true ? p.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          if (selected != null)
            if (onTick == null) ...[
              CheckMark(on: selected!),
              const SizedBox(width: 12),
            ] else ...[
              Semantics(
                checked: selected,
                child: Pressable(
                  key: ValueKey('kisti-tick-$shareId'),
                  radius: 12,
                  onTap: onTick,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: CheckMark(on: selected!),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (mine)
                      Container(
                        margin: const EdgeInsetsDirectional.only(start: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: p.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('kisti.mine'.tr(), style: TextStyle(fontSize: 11, color: p.primary)),
                      ),
                  ],
                ),
                if (owner != null && owner!.isNotEmpty)
                  Text(
                    owner!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ?detail,
                ?memberAll,
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (onChipTap == null) chip else Pressable(radius: 20, onTap: onChipTap, child: chip),
          if (onAdd != null) ...[
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: 'kisti.recordOne'.tr(),
              child: Pressable(
                key: ValueKey('kisti-add-$shareId'),
                radius: 16,
                onTap: onAdd,
                child: InsetBox(
                  radius: 16,
                  padding: const EdgeInsets.all(6),
                  child: Icon(Icons.add_rounded, size: 20, color: p.primary),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
