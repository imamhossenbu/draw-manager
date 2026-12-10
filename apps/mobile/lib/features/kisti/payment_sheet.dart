import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import 'kisti_models.dart';

/// One name's instalment for a round: date and method for everyone; transaction ID and note
/// only when the server sent them (manager or the name's owner).
Future<void> showPaymentDetailSheet(
  BuildContext context, {
  required ShareKisti item,
  required bool canEdit,
  required Future<void> Function() onEdit,
  required Future<void> Function() onDelete,
  String? ownerName,
}) =>
    showAppSheet<void>(context, builder: (_) => _PaymentDetail(item: item, ownerName: ownerName));

class _PaymentDetail extends StatelessWidget {
  const _PaymentDetail({required this.item, this.ownerName});
  final ShareKisti item;
  final String? ownerName;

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
      ]),
    );
  }
}
