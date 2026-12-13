import 'package:easy_localization/easy_localization.dart';

import '../../core/fmt.dart';

/// Keyset cursor of the list, ordered by (created_at, id) descending: rows sharing one created_at
/// (a migration inserts many in one statement) are told apart by id, so none is skipped between pages.
typedef NotificationCursor = ({String createdAt, String id});

/// One row of `notifications` (RLS: my own rows), with the committee name joined in.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    this.committeeId,
    this.committeeName,
    required this.data,
    required this.createdAt,
    this.readAt,
    String? createdAtRaw,
  }) : createdAtRaw = createdAtRaw ?? '';

  final String id;
  final String kind;

  /// Null for kinds that belong to no committee (broadcast).
  final String? committeeId;
  final String? committeeName;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final DateTime? readAt;

  /// `created_at` exactly as the server sent it (microseconds kept): the paging cursor needs it.
  final String createdAtRaw;

  /// Where the next page starts after this row.
  NotificationCursor get cursor =>
      (createdAt: createdAtRaw.isEmpty ? createdAt.toUtc().toIso8601String() : createdAtRaw, id: id);

  bool get isRead => readAt != null;

  /// What `notifications` is asked for: every column plus the committee's name.
  static const columns = '*, committees(name)';

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final committee = j['committees'];
    final data = j['data'];
    final readAt = j['read_at'] as String?;
    return AppNotification(
      id: j['id'] as String,
      kind: j['kind'] as String,
      committeeId: j['committee_id'] as String?,
      committeeName: committee is Map ? committee['name'] as String? : null,
      data: data is Map ? data.cast<String, dynamic>() : const {},
      createdAt: DateTime.parse(j['created_at'] as String),
      createdAtRaw: j['created_at'] as String,
      readAt: readAt == null ? null : DateTime.parse(readAt),
    );
  }

  AppNotification markedRead(DateTime at) => isRead
      ? this
      : AppNotification(
          id: id,
          kind: kind,
          committeeId: committeeId,
          committeeName: committeeName,
          data: data,
          createdAt: createdAt,
          readAt: at,
          createdAtRaw: createdAtRaw);
}

/// Looks up a translation with `{name}` placeholders; swapped for a fake in tests.
typedef Translate = String Function(String key, {Map<String, String>? args});

String _tr(String key, {Map<String, String>? args}) => key.tr(namedArgs: args);

const _bnMonthsOf = [
  'জানুয়ারির', 'ফেব্রুয়ারির', 'মার্চের', 'এপ্রিলের', 'মের', 'জুনের',
  'জুলাইয়ের', 'আগস্টের', 'সেপ্টেম্বরের', 'অক্টোবরের', 'নভেম্বরের', 'ডিসেম্বরের',
];
const _bnMonths = [
  'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন',
  'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
];
const _enMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "2026-12-25" -> local date, or null when it is not one.
DateTime? _day(Object? v) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch('${v ?? ''}');
  return m == null ? null : DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
}

/// Same shape as send-push/text.ts `dayRangeOf`: "১–৭ ডিসেম্বরের", "৫ ডিসেম্বরের",
/// "২৮ নভেম্বর–৩ ডিসেম্বরের" (English: "1–7 December", "28 November–3 December").
String dayRangeText(Object? from, Object? to, {required bool bangla}) {
  final a = _day(from), b = _day(to ?? from);
  if (a == null || b == null) return '$from';
  String n(int v) => bangla ? bnDigits('$v') : '$v';
  final months = bangla ? _bnMonths : _enMonths;
  final tail = bangla ? _bnMonthsOf[b.month - 1] : months[b.month - 1];
  if (a.year == b.year && a.month == b.month) {
    return a.day == b.day ? '${n(a.day)} $tail' : '${n(a.day)}–${n(b.day)} $tail';
  }
  return '${n(a.day)} ${months[a.month - 1]}–${n(b.day)} $tail';
}

/// The title and body of [n] in the app's words: the same sentences as the push the server sends
/// (supabase/functions/send-push/text.ts), with dates and money in the app's formats.
({String title, String body}) notificationText(AppNotification n, {required bool bangla, Translate tr = _tr}) {
  final d = n.data;
  String s(String key) => '${d[key] ?? ''}';
  int? i(String key) => d[key] is num ? (d[key] as num).toInt() : int.tryParse(s(key));
  String cash(String key) => money(i(key) ?? 0, bangla: bangla);
  String round() => ordinal(i('round_number') ?? 0, bangla: bangla);
  String date() {
    final v = _day(d['scheduled_date']);
    return v == null ? s('scheduled_date') : dateLong(v, bangla: bangla);
  }

  final committee = s('committee_name').isNotEmpty ? s('committee_name') : (n.committeeName ?? '');
  String k(String part) => 'notifications.kinds.${n.kind}.$part';
  ({String title, String body}) make(String title, String body) => (title: title, body: body);

  switch (n.kind) {
    case 'join_request':
      return make(tr(k('title')), tr(k('body'), args: {'name': s('display_name'), 'committee': committee}));
    case 'join_approved' || 'join_rejected':
      return make(tr(k('title')), tr(k('body'), args: {'committee': committee}));
    case 'payment_recorded':
      if (d['from_day'] != null) {
        return make(
          tr(k('title')),
          tr(k('bodyDaily'), args: {
            'label': s('label'),
            'range': dayRangeText(d['from_day'], d['to_day'], bangla: bangla),
            'amount': cash('amount'),
          }),
        );
      }
      return make(tr(k('title')), tr(k('body'), args: {'label': s('label'), 'amount': cash('amount'), 'round': round()}));
    case 'draw_result':
      return make(tr(k('title'), args: {'round': round()}), tr(k('body'), args: {'label': s('label'), 'pot': cash('pot')}));
    case 'draw_excluded':
      return make(tr(k('title')), tr(k('body'), args: {'label': s('label')}));
    case 'draw_cancelled':
      return make(
        tr(k('title'), args: {'round': round()}),
        s('label').isNotEmpty ? tr(k('body'), args: {'label': s('label'), 'reason': s('reason')}) : (s('reason').isNotEmpty ? s('reason') : committee),
      );
    case 'date_changed':
      return make(tr(k('title')), tr(k('body'), args: {'round': round(), 'date': date()}));
    case 'pot_changed':
      return make(tr(k('title')), tr(k('body'), args: {'committee': committee, 'round': round(), 'pot': cash('pot')}));
    case 'payout_given':
      return make(tr(k('title')), tr(k('body'), args: {'label': s('label'), 'pot': cash('pot')}));
    case 'reminder_due':
      if (d['days'] != null) {
        final due = (i('amount') ?? 0) * (i('days') ?? 0);
        return make(
          tr(k('title')),
          tr(k('bodyDaily'), args: {
            'label': s('label'),
            'round': round(),
            'days': bangla ? bnDigits('${i('days') ?? 0}') : '${i('days') ?? 0}',
            'amount': due > 0 ? ' (${money(due, bangla: bangla)})' : '',
          }),
        );
      }
      return make(tr(k('title')), tr(k('body'), args: {'label': s('label'), 'date': date()}));
    case 'draw_today':
      return make(tr(k('title')), tr(k('body'), args: {'committee': committee, 'round': round()}));
    case 'manager_changed':
      return make(tr(k('title')), tr(k('body'), args: {'committee': committee, 'name': s('manager_name')}));
    case 'broadcast':
      return make(s('title'), s('body'));
    default:
      return make(tr('notifications.kinds.unknown.title'), committee);
  }
}
