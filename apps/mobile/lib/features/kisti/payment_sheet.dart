import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/fmt.dart';
import '../../core/surfaces.dart';
import '../../widgets/common.dart';
import 'kisti_models.dart';

/// What the manager filled in on [showPaymentSheet]. Blank txn/note are null.
class PaymentForm {
  const PaymentForm({required this.paidOn, required this.method, this.txn, this.note});
  final DateTime paidOn;
  final PayMethod method;
  final String? txn;
  final String? note;
}

/// The record/edit form: date (today by default, no future days), method (cash by default) and,
/// with [withDetails], transaction ID and note. Starts from [existing] when editing. Null when
/// closed without saving.
Future<PaymentForm?> showPaymentSheet(
  BuildContext context, {
  required String title,
  PaymentInfo? existing,
  bool withDetails = true,
  required DateTime today,
}) =>
    showAppSheet<PaymentForm>(
      context,
      builder: (_) => _PaymentFormSheet(title: title, existing: existing, withDetails: withDetails, today: today),
    );

class _PaymentFormSheet extends StatefulWidget {
  const _PaymentFormSheet({required this.title, this.existing, required this.withDetails, required this.today});
  final String title;
  final PaymentInfo? existing;
  final bool withDetails;
  final DateTime today;

  @override
  State<_PaymentFormSheet> createState() => _PaymentFormSheetState();
}

class _PaymentFormSheetState extends State<_PaymentFormSheet> {
  late DateTime _paidOn = widget.existing?.paidOn ?? widget.today;
  late PayMethod _method = widget.existing?.method ?? PayMethod.cash;
  late final _txn = TextEditingController(text: widget.existing?.txnId ?? '');
  late final _note = TextEditingController(text: widget.existing?.note ?? '');

  @override
  void dispose() {
    _txn.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final today = widget.today;
    final earliest = DateTime(today.year - 5, today.month, today.day);
    final d = await showCalendarSheet(
      context,
      initial: _paidOn,
      first: _paidOn.isBefore(earliest) ? _paidOn : earliest,
      last: today,
      today: today,
    );
    if (d != null && mounted) setState(() => _paidOn = d);
  }

  Future<void> _save() async {
    // Only while this sheet is on top, so a double tap answers once.
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    String? clean(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.of(context).pop(PaymentForm(
      paidOn: _paidOn,
      method: _method,
      txn: widget.withDetails ? clean(_txn) : null,
      note: widget.withDetails ? clean(_note) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    const methods = PayMethod.values;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.4)),
          const SizedBox(height: 16),
          FieldLabel('kisti.detail.date'.tr()),
          const SizedBox(height: 6),
          Pressable(
            key: const ValueKey('kisti-date'),
            radius: AppRadii.field,
            onTap: _pickDate,
            child: InsetBox(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              child: Row(children: [
                Expanded(child: Text(dateLong(_paidOn, bangla: bangla), style: TextStyle(fontSize: 16, color: p.text))),
                Icon(Icons.calendar_month_rounded, size: 20, color: p.primary),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          FieldLabel('kisti.detail.method'.tr()),
          const SizedBox(height: 8),
          for (var i = 0; i < methods.length; i += 2) ...[
            Row(children: [
              for (final m in methods.sublist(i, i + 2 > methods.length ? methods.length : i + 2)) ...[
                if (m != methods[i]) const SizedBox(width: 10),
                Expanded(
                  child: OptionCard(
                    title: m.labelKey.tr(),
                    selected: _method == m,
                    onTap: () => setState(() => _method = m),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 10),
          ],
          if (widget.withDetails) ...[
            const SizedBox(height: 6),
            AppField(
              key: const ValueKey('kisti-txn'),
              controller: _txn,
              label: 'kisti.detail.txn'.tr(),
              hint: 'kisti.form.optional'.tr(),
              textInputAction: TextInputAction.next,
              maxLength: 100,
            ),
            const SizedBox(height: 16),
            AppField(
              key: const ValueKey('kisti-note'),
              controller: _note,
              label: 'kisti.detail.note'.tr(),
              hint: 'kisti.form.optional'.tr(),
              textInputAction: TextInputAction.done,
              maxLength: 300,
            ),
          ],
          const SizedBox(height: 22),
          AppButton(label: 'kisti.form.save'.tr(), onPressed: _save),
        ]),
      ),
    );
  }
}

/// One name's instalment for a round: date and method for everyone; transaction ID and note
/// only when the server sent them (manager or the name's owner). With [canEdit], "change" and
/// "delete" close the sheet and then run [onEdit] / [onDelete].
Future<void> showPaymentDetailSheet(
  BuildContext context, {
  required ShareKisti item,
  required bool canEdit,
  required Future<void> Function() onEdit,
  required Future<void> Function() onDelete,
  String? ownerName,
}) =>
    showAppSheet<void>(
      context,
      builder: (_) => _PaymentDetail(
        item: item,
        ownerName: ownerName,
        canEdit: canEdit,
        onEdit: onEdit,
        onDelete: onDelete,
      ),
    );

class _PaymentDetail extends StatelessWidget {
  const _PaymentDetail({
    required this.item,
    this.ownerName,
    required this.canEdit,
    required this.onEdit,
    required this.onDelete,
  });
  final ShareKisti item;
  final String? ownerName;
  final bool canEdit;
  final Future<void> Function() onEdit;
  final Future<void> Function() onDelete;

  /// Closes the sheet (once, even on a double tap), then runs [action].
  void _closeThen(BuildContext context, Future<void> Function() action) {
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    Navigator.of(context).pop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final pay = item.payment;

    Widget row(String labelKey, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 120,
              child: Text(labelKey.tr(), style: TextStyle(fontSize: 14, color: p.muted)),
            ),
            Expanded(child: Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          ]),
        );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('kisti.detail.title'.tr(), style: TextStyle(fontSize: 13, color: p.muted)),
        const SizedBox(height: 4),
        Text(item.label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        if (ownerName != null && ownerName!.isNotEmpty)
          Text(ownerName!, style: TextStyle(fontSize: 14, color: p.muted)),
        const SizedBox(height: 14),
        InsetBox(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: pay == null
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('kisti.paid'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                )
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  row('kisti.detail.date', dateLong(pay.paidOn, bangla: bangla)),
                  row('kisti.detail.method', pay.method.labelKey.tr()),
                  if (pay.txnId != null && pay.txnId!.isNotEmpty) row('kisti.detail.txn', pay.txnId!),
                  if (pay.note != null && pay.note!.isNotEmpty) row('kisti.detail.note', pay.note!),
                ]),
        ),
        if (canEdit && pay != null) ...[
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _closeThen(context, onEdit),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text('kisti.edit'.tr()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: p.danger),
                onPressed: () => _closeThen(context, onDelete),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text('kisti.delete'.tr()),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}
