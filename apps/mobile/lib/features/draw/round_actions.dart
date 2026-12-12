import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import '../kisti/kisti_models.dart';
import '../kisti/payment_sheet.dart';
import 'draw_logic.dart';
import 'draw_providers.dart';

// The manager's after-draw actions. Each returns true when the server took it; a server error
// shows as a toast and returns false. The live rounds channel refreshes the tab as well.

DateTime _today() => dhakaToday(DateTime.now().toUtc());

DateTime _dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

void _reload(WidgetRef ref, Committee committee) => ref
  ..invalidate(roundsProvider(committee.id))
  ..invalidate(cancelledDrawsProvider(committee.id));

/// Runs [write]; on success reloads the rounds and toasts [done], on failure toasts the error.
Future<bool> _send(BuildContext context, WidgetRef ref, Committee committee, Future<void> Function() write,
    String Function() done) async {
  try {
    await write();
  } catch (e) {
    if (context.mounted) showError(context, friendlyError(e));
    return false;
  }
  // The ref goes with the tab: nothing to reload once it is gone.
  if (!context.mounted) return true;
  _reload(ref, committee);
  showOk(context, done());
  return true;
}

/// Picks a new date for an upcoming round (today or later), confirms, then sends it.
Future<bool> changeRoundDate(BuildContext context, WidgetRef ref,
    {required Committee committee, required RoundLite round}) async {
  final today = _today();
  final old = round.scheduledDate == null ? null : _dayOf(round.scheduledDate!);
  final picked = await showCalendarSheet(
    context,
    initial: old == null || old.isBefore(today) ? today : old,
    first: today,
    last: DateTime(today.year + 2, today.month, today.day),
    today: today,
  );
  if (picked == null || !context.mounted) return false;
  final date = _dayOf(picked);
  if (date == old) return false;
  final bangla = isBangla(context);
  final ok = await confirmDialog(
    context,
    title: 'draw.dateConfirmTitle'.tr(),
    body: 'draw.dateConfirmBody'.tr(namedArgs: {
      'n': ordinal(round.number, bangla: bangla),
      'old': old == null ? '–' : dateLong(old, bangla: bangla),
      'new': dateLong(date, bangla: bangla),
    }),
    confirmLabel: 'draw.dateConfirm'.tr(),
  );
  if (!ok || !context.mounted) return false;
  return _send(context, ref, committee, () => ref.read(drawRepositoryProvider).setRoundDate(round.id, date),
      () => 'draw.dateChanged'.tr());
}

/// Asks for a reason (required) and cancels the draw of [round] won by [winnerLabel].
Future<bool> cancelRoundDraw(BuildContext context, WidgetRef ref,
    {required Committee committee, required RoundLite round, required String winnerLabel}) async {
  final reason = await showAppDialog<String>(context, builder: (_) => _CancelDialog(winnerLabel: winnerLabel));
  if (reason == null || reason.trim().isEmpty || !context.mounted) return false;
  final ok = await _send(context, ref, committee, () => ref.read(drawRepositoryProvider).cancelDraw(round.id, reason),
      () => 'draw.cancelledToast'.tr());
  // Cancelling the last draw reopens a finished committee.
  if (ok && context.mounted) ref.invalidate(committeeProvider(committee.id));
  return ok;
}

/// Date (today by default, none in the future) and method of handing the pot to the winner;
/// starts from the saved values when it was already marked.
Future<bool> markRoundPayout(BuildContext context, WidgetRef ref,
    {required Committee committee, required RoundLite round}) async {
  final given = round.payoutGivenAt?.toLocal();
  final form = await showPaymentSheet(
    context,
    title: round.isPaidOut ? 'draw.editPayout'.tr() : 'draw.markPayout'.tr(),
    existing: given == null
        ? null
        : PaymentInfo(id: round.id, paidOn: _dayOf(given), method: PayMethod.parse(round.payoutMethod) ?? PayMethod.cash),
    withDetails: false,
    today: _today(),
  );
  if (form == null || !context.mounted) return false;
  return _send(context, ref, committee,
      () => ref.read(drawRepositoryProvider).markPayout(round.id, form.method, form.paidOn), () => 'draw.payoutDone'.tr());
}

class _CancelDialog extends StatefulWidget {
  const _CancelDialog({required this.winnerLabel});
  final String winnerLabel;

  @override
  State<_CancelDialog> createState() => _CancelDialogState();
}

class _CancelDialogState extends State<_CancelDialog> {
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reason.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Pops only while this dialog is on top, so a double tap answers once.
  void _answer(String? value) {
    if (ModalRoute.of(context)?.isCurrent ?? false) Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final reason = _reason.text.trim();
    return AppDialog(
      title: 'draw.cancelTitle'.tr(),
      body: 'draw.cancelBody'.tr(namedArgs: {'label': widget.winnerLabel}),
      field: _reason,
      fieldHint: 'draw.cancelReason'.tr(),
      danger: true,
      confirmLabel: 'draw.cancelConfirm'.tr(),
      cancelLabel: 'draw.keep'.tr(),
      onCancel: () => _answer(null),
      onConfirm: reason.isEmpty ? null : () => _answer(reason),
    );
  }
}
