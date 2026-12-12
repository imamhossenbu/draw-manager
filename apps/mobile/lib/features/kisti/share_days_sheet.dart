import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../draw/draw_logic.dart' show dhakaToday;
import 'kisti_providers.dart';
import 'payment_sheet.dart';

/// One name's calendar for a daily round's period: paid days green, due days red, days still
/// to come grey. With [canWrite] (the manager, committee not blocked) two taps pick a range of
/// days, recorded together with one date and method; anyone else only looks. After a write the
/// day list behind (through [ref]) and the history read again.
Future<void> showShareDaysSheet(
  BuildContext context,
  WidgetRef ref, {
  required Committee committee,
  required RoundLite round,
  required String shareId,
  required String label,
  required bool canWrite,
  DateTime Function() clock = DateTime.now,
}) =>
    showAppSheet<void>(
      context,
      builder: (_) => ShareDaysSheet(
        committee: committee,
        round: round,
        shareId: shareId,
        label: label,
        canWrite: canWrite,
        clock: clock,
        onWritten: () {
          if (!context.mounted) return;
          ref
            ..invalidate(dayKistiProvider)
            ..invalidate(paymentLogProvider(committee.id));
        },
      ),
    );

class ShareDaysSheet extends ConsumerStatefulWidget {
  const ShareDaysSheet({
    super.key,
    required this.committee,
    required this.round,
    required this.shareId,
    required this.label,
    required this.canWrite,
    required this.onWritten,
    this.clock = DateTime.now,
  });
  final Committee committee;
  final RoundLite round;
  final String shareId;
  final String label;
  final bool canWrite;
  final VoidCallback onWritten;
  final DateTime Function() clock;

  /// Key of the cell for [d], for tests.
  static Key dayKey(DateTime d) => ValueKey('sharecal-${d.year}-${d.month}-${d.day}');

  @override
  ConsumerState<ShareDaysSheet> createState() => _ShareDaysSheetState();
}

class _ShareDaysSheetState extends ConsumerState<ShareDaysSheet> {
  /// The month on screen; null until the period is known.
  DateTime? _month;

  /// The range's first tap and second tap (either order).
  DateTime? _a, _b;

  /// True while the range's form is open or its write is with the server.
  bool _working = false;

  /// True while the write is with the server (the button spins).
  bool _saving = false;

  static const _weekdays = ['sat', 'sun', 'mon', 'tue', 'wed', 'thu', 'fri'];

  DateTime _today() => dhakaToday(widget.clock().toUtc());

  ({DateTime from, DateTime to})? get _range {
    final a = _a;
    if (a == null) return null;
    final b = _b ?? a;
    return b.isBefore(a) ? (from: b, to: a) : (from: a, to: b);
  }

  static int _days(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;

  String _n(int v) => isBangla(context) ? bnDigits('$v') : '$v';

  /// First tap starts a range, the second ends it, a third starts a new one.
  void _pick(DateTime d) {
    HapticFeedback.selectionClick();
    setState(() {
      if (_a == null || _b != null) {
        _a = d;
        _b = null;
      } else {
        _b = d;
      }
    });
  }

  /// Runs [_recordRange] once at a time; a server error shows as a toast.
  Future<void> _record() async {
    if (_working) return;
    _working = true;
    try {
      await _recordRange();
    } catch (e) {
      if (mounted) showError(context, friendlyError(e));
    } finally {
      _working = false;
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _recordRange() async {
    final range = _range;
    if (range == null) return;
    final k = _days(range.from, range.to);
    final form = await showPaymentSheet(
      context,
      title: 'kisti.daily.rangeSheet'.tr(namedArgs: {'label': widget.label, 'k': _n(k)}),
      today: _today(),
    );
    if (form == null || !mounted) return;
    setState(() => _saving = true);
    final count = await ref.read(kistiRepositoryProvider).recordDays(
          shareId: widget.shareId,
          from: range.from,
          to: range.to,
          paidOn: form.paidOn,
          method: form.method,
          txn: form.txn,
          note: form.note,
        );
    widget.onWritten();
    if (!mounted) return;
    ref.invalidate(shareDaysProvider);
    setState(() => _a = _b = null);
    // Days paid before are skipped by the server.
    final skipped = k - count;
    showOk(
      context,
      skipped > 0
          ? 'kisti.daily.recordedSkipped'.tr(namedArgs: {'n': _n(count), 'm': _n(skipped)})
          : 'kisti.daily.recorded'.tr(namedArgs: {'n': _n(count)}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final period = ref.watch(roundPeriodProvider((committeeId: widget.committee.id, roundId: widget.round.id)));
    final pv = period.value;
    final days = pv == null
        ? null
        : ref.watch(shareDaysProvider((shareId: widget.shareId, from: pv.from, to: pv.to)));
    final err = (pv == null ? period.error : null) ?? (days?.value == null ? days?.error : null);

    final Widget body;
    final String state;
    if (err != null) {
      state = 'error';
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          Text(friendlyError(err), textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => ref
              ..invalidate(roundPeriodProvider)
              ..invalidate(shareDaysProvider),
            child: Text('committee.retry'.tr()),
          ),
        ]),
      );
    } else if (pv == null || days?.value == null) {
      state = 'loading';
      body = const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: AppLoader()));
    } else {
      state = 'data';
      body = _calendar(context, pv, days!.value!);
    }

    final paidCount = days?.value?.length;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.label, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            [
              'kisti.roundChip'.tr(namedArgs: {'n': ordinal(widget.round.number, bangla: bangla)}),
              if (pv != null && paidCount != null)
                'kisti.daily.days'.tr(namedArgs: {'paid': _n(paidCount), 'total': _n(_days(pv.from, pv.to))}),
            ].join(' · '),
            style: TextStyle(fontSize: 13.5, color: p.muted),
          ),
          const SizedBox(height: 12),
          StateSwitcher(state: state, child: body),
        ]),
      ),
    );
  }

  Widget _calendar(BuildContext context, ({DateTime from, DateTime to}) period, Set<DateTime> paid) {
    final p = context.palette;
    final m = Motion.of(context);
    final bangla = isBangla(context);
    final today = _today();
    final anchor = today.isBefore(period.from) ? period.from : (today.isAfter(period.to) ? period.to : today);
    final month = _month ??= DateTime(anchor.year, anchor.month);
    final canPrev = month.isAfter(DateTime(period.from.year, period.from.month));
    final canNext = month.isBefore(DateTime(period.to.year, period.to.month));
    final range = widget.canWrite ? _range : null;

    // Saturday-first week: Saturday (6) is column 0.
    final lead = (month.weekday + 1) % 7;
    final count = DateUtils.getDaysInMonth(month.year, month.month);
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var d = 1; d <= count; d++) _cell(context, DateTime(month.year, month.month, d), period, paid, today, range),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox());
    }

    Widget legend(Color c, String key) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(key.tr(), style: TextStyle(fontSize: 12.5, color: p.muted)),
        ]);

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        CircleIconButton(
          icon: Icons.chevron_left_rounded,
          tooltip: 'calendar.prev'.tr(),
          onPressed: canPrev ? () => setState(() => _month = DateTime(month.year, month.month - 1)) : null,
        ),
        Expanded(
          child: Text(
            monthYear(month, bangla: bangla),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: p.text),
          ),
        ),
        CircleIconButton(
          icon: Icons.chevron_right_rounded,
          tooltip: 'calendar.next'.tr(),
          onPressed: canNext ? () => setState(() => _month = DateTime(month.year, month.month + 1)) : null,
        ),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        for (final w in _weekdays)
          Expanded(
            child: Text('calendar.wd.$w'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.muted)),
          ),
      ]),
      const SizedBox(height: 6),
      AnimatedSwitcher(
        duration: m.fast,
        switchInCurve: MotionTokens.enter,
        switchOutCurve: MotionTokens.exit,
        child: Column(
          key: ValueKey(month),
          children: [
            for (var r = 0; r < cells.length; r += 7)
              Row(children: [for (final c in cells.sublist(r, r + 7)) Expanded(child: c)]),
          ],
        ),
      ),
      const SizedBox(height: 12),
      Wrap(spacing: 16, runSpacing: 6, alignment: WrapAlignment.center, children: [
        legend(p.primary, 'kisti.daily.legendPaid'),
        legend(p.danger, 'kisti.daily.legendDue'),
        legend(p.muted, 'kisti.daily.legendFuture'),
      ]),
      if (widget.canWrite) ...[
        const SizedBox(height: 14),
        Text('kisti.daily.rangeHint'.tr(),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.muted, height: 1.4)),
        AnimatedSize(
          duration: m.normal,
          curve: MotionTokens.enter,
          child: range == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: FilledButton(
                    onPressed: _saving ? null : _record,
                    child: _saving
                        ? AppLoader(size: 22, stroke: 2.6, color: p.primary)
                        : Text('kisti.daily.recordRange'.tr(namedArgs: {'k': _n(_days(range.from, range.to))})),
                  ),
                ),
        ),
      ],
    ]);
  }

  Widget _cell(
    BuildContext context,
    DateTime d,
    ({DateTime from, DateTime to}) period,
    Set<DateTime> paid,
    DateTime today,
    ({DateTime from, DateTime to})? range,
  ) {
    final p = context.palette;
    final m = Motion.of(context);
    final label = isBangla(context) ? bnDigits('${d.day}') : '${d.day}';
    final inPeriod = !d.isBefore(period.from) && !d.isAfter(period.to);
    if (!inPeriod) {
      return SizedBox(
        height: 44,
        child: Center(
          child: Text(label,
              key: ShareDaysSheet.dayKey(d),
              style: TextStyle(fontSize: 15, color: p.muted.withValues(alpha: 0.35))),
        ),
      );
    }
    final tone = paid.contains(d) ? p.primary : (d.isAfter(today) ? p.muted : p.danger);
    final picked = range != null && !d.isBefore(range.from) && !d.isAfter(range.to);
    return SizedBox(
      height: 44,
      child: Center(
        child: GestureDetector(
          key: ShareDaysSheet.dayKey(d),
          behavior: HitTestBehavior.opaque,
          onTap: widget.canWrite ? () => _pick(d) : null,
          child: AnimatedContainer(
            duration: m.fast,
            curve: MotionTokens.enter,
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tone.withValues(alpha: picked ? 0.32 : 0.14),
              border: picked ? Border.all(color: p.text, width: 2) : null,
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: d == today || picked ? FontWeight.w700 : FontWeight.w500,
                color: tone,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
