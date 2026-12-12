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
  const PaymentInfo({
    required this.id,
    required this.paidOn,
    required this.method,
    this.txnId,
    this.note,
    this.forDate,
  });
  final String id;
  final DateTime paidOn;
  final PayMethod method;
  final String? txnId;
  final String? note;

  /// The instalment day it pays (daily committees); null for a per-draw payment.
  final DateTime? forDate;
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

/// One name on one day of a daily committee, plus how many days of the draw's period it has paid.
class DayKisti {
  const DayKisti({
    required this.shareId,
    required this.label,
    required this.memberId,
    required this.paid,
    required this.paidDays,
    required this.totalDays,
    this.payment,
  });
  final String shareId;
  final String label;
  final String memberId;

  /// Paid for the chosen day.
  final bool paid;

  /// The chosen day's payment, when [paid].
  final PaymentInfo? payment;
  final int paidDays;
  final int totalDays;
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
    this.forDate,
  });

  /// insert | update | delete
  final String action;
  final String roundId;
  final String shareId;
  final int amount;
  final DateTime? paidOn;
  final DateTime? oldPaidOn;
  final String? method;

  /// The instalment day (daily committees); null for a per-draw payment.
  final DateTime? forDate;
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
        forDate: j['for_date'] == null ? null : _date(j['for_date']),
        actorId: (j['actor_id'] as String?) ?? '',
        at: _date(j['at']),
      );
}
