enum PayMethod {
  cash,
  bkash,
  nagad,
  rocket,
  bank,
  other;

  String get wire => name;
  String get labelKey => 'kisti.method.$name';

  static PayMethod? parse(String? s) {
    for (final m in values) {
      if (m.name == s) return m;
    }
    return null;
  }
}

DateTime _date(Object? v) => DateTime.parse(v as String);

class PaymentInfo {
  const PaymentInfo({required this.id, required this.paidOn, required this.method, this.txnId, this.note});
  final String id;
  final DateTime paidOn;
  final PayMethod method;
  final String? txnId;
  final String? note;
}

class ShareKisti {
  const ShareKisti({
    required this.shareId,
    required this.label,
    required this.memberId,
    required this.paid,
    this.payment,
  });
  final String shareId;
  final String label;
  final String memberId;
  final bool paid;
  final PaymentInfo? payment;
}

class PaymentLogEntry {
  const PaymentLogEntry({
    required this.action,
    required this.roundId,
    required this.shareId,
    required this.amount,
    required this.actorId,
    required this.at,
    this.paidOn,
    this.oldPaidOn,
    this.method,
  });

  /// insert | update | delete
  final String action;
  final String roundId;
  final String shareId;
  final int amount;
  final DateTime? paidOn;
  final DateTime? oldPaidOn;
  final String? method;
  final String actorId;
  final DateTime at;

  factory PaymentLogEntry.fromJson(Map<String, dynamic> j) => PaymentLogEntry(
        action: j['action'] as String,
        roundId: (j['round_id'] as String?) ?? '',
        shareId: (j['share_id'] as String?) ?? '',
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        paidOn: j['paid_on'] == null ? null : _date(j['paid_on']),
        oldPaidOn: j['old_paid_on'] == null ? null : _date(j['old_paid_on']),
        method: j['method'] as String?,
        actorId: (j['actor_id'] as String?) ?? '',
        at: _date(j['at']),
      );
}
