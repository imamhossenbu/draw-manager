import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import '../draw/draw_logic.dart' show dhakaToday;
import 'kisti_models.dart';
import 'kisti_providers.dart';
import 'kisti_shared.dart';
import 'payment_log_sheet.dart';
import 'payment_sheet.dart';
import 'share_days_sheet.dart';

/// The day a daily round opens on: [today] clamped into [period] (a round still to come opens on
/// its first day, a past one on its last).
DateTime defaultKistiDay(RoundPeriod period, DateTime today) => _clamp(today, period);

DateTime _clamp(DateTime d, RoundPeriod p) => d.isBefore(p.from) ? p.from : (d.isAfter(p.to) ? p.to : d);

/// Daily committee, one round: a day picker (only days of the round's period) and every name's
/// instalment for that day, with its paid days in the period. With the manager's rights the day's
/// due names can be ticked and recorded together, or one by one; paid ones changed or deleted
/// until the round is drawn. Tapping a name opens its calendar ([showShareDaysSheet]).
class DailyKistiView extends ConsumerStatefulWidget {
  const DailyKistiView({
    super.key,
    required this.committee,
    required this.round,
    required this.isManager,
    this.clock = DateTime.now,
  });
  final Committee committee;
  final RoundLite round;
  final bool isManager;

  /// Injectable for tests; "today" is its Dhaka date.
  final DateTime Function() clock;

  @override
  ConsumerState<DailyKistiView> createState() => _DailyKistiViewState();
}

class _DailyKistiViewState extends ConsumerState<DailyKistiView> with KistiWriteFlows {
  /// The chosen day (local midnight); null until the period is known.
  DateTime? _day;

  Committee get _c => widget.committee;
  RoundLite get _round => widget.round;
  bool get _canManage => widget.isManager && !_c.isBlocked;
  ({String committeeId, String roundId}) get _roundKey => (committeeId: _c.id, roundId: _round.id);

  @override
  DateTime kistiToday() => dhakaToday(widget.clock().toUtc());

  /// Pull to refresh: the round dates (and with them the period), the names, every day's list
  /// and every calendar read again. Payments have no Realtime feed; this is how another phone's
  /// writes show up, as in the per-draw list.
  Future<void> _refresh() async {
    ref
      ..invalidate(roundsProvider(_c.id))
      ..invalidate(membersProvider(_c.id))
      ..invalidate(roundPeriodProvider(_roundKey))
      ..invalidate(dayKistiProvider)
      ..invalidate(shareDaysProvider);
    try {
      final period = await ref.read(roundPeriodProvider(_roundKey).future);
      final day = _day;
      if (day != null) {
        await ref.read(dayKistiProvider((committeeId: _c.id, roundId: _round.id, day: _clamp(day, period))).future);
      }
    } catch (_) {/* the error state shows it */}
  }

  /// After a write: every day's list (a range may cover several), the calendars and the history.
  @override
  void written() {
    if (!mounted) return;
    ref
      ..invalidate(dayKistiProvider)
      ..invalidate(shareDaysProvider)
      ..invalidate(paymentLogProvider(_c.id));
  }

  void _goTo(DateTime day) {
    HapticFeedback.selectionClick();
    setState(() {
      _day = day;
      // A tick means "this name, this day": a new day starts with none.
      selectedShares.clear();
    });
  }

  Future<void> _recordSelected(DateTime day, List<String> shareIds) => recordSelectedFlow(
        shareIds,
        (form) => kistiRepo.recordDayBulk(
          committeeId: _c.id,
          day: day,
          shareIds: shareIds,
          paidOn: form.paidOn,
          method: form.method,
        ),
      );

  Future<void> _recordOne(DateTime day, DayKisti k) => recordOneFlow(
        k.shareId,
        k.label,
        (form) => kistiRepo.recordDays(
          shareId: k.shareId,
          from: day,
          to: day,
          paidOn: form.paidOn,
          method: form.method,
          txn: form.txn,
          note: form.note,
        ),
      );

  Future<void> _openCalendar(DayKisti k) => guarded(() => showShareDaysSheet(
        context,
        ref,
        committee: _c,
        round: _round,
        shareId: k.shareId,
        label: k.label,
        canWrite: _canManage,
        clock: widget.clock,
      ));

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(roundPeriodProvider(_roundKey));
    final pv = period.value;
    final Widget body;
    final String state;
    List<String> selected = const [];
    DateTime? day;
    if (pv == null && period.hasError) {
      state = 'error';
      body = TabError(error: period.error!, onRetry: _refresh);
    } else if (pv == null) {
      state = 'loading';
      body = const SkeletonList(blocks: [150, 64, 64, 64]);
    } else {
      state = 'data';
      // Kept inside the period, also when a date change moves it.
      day = _day = _clamp(_day ?? defaultKistiDay(pv, kistiToday()), pv);
      final kisti = ref.watch(dayKistiProvider((committeeId: _c.id, roundId: _round.id, day: day)));
      // Only names still due count; one paid meanwhile drops out of the selection.
      final dueIds = [for (final k in kisti.value ?? const <DayKisti>[]) if (!k.paid) k.shareId];
      selected = [for (final id in dueIds) if (selectedShares.contains(id)) id];
      body = _content(context, pv, day, kisti, dueIds);
    }

    final barDay = day;
    return Column(children: [
      Expanded(child: StateSwitcher(state: '${_round.id}:$state', child: body)),
      if (_canManage) selectionBar(barDay == null ? const [] : selected, () => _recordSelected(barDay!, selected)),
    ]);
  }

  Widget _content(
    BuildContext context,
    RoundPeriod period,
    DateTime day,
    AsyncValue<List<DayKisti>> kisti,
    List<String> dueIds,
  ) {
    final list = kisti.value;
    final today = kistiToday();
    final inPeriod = !today.isBefore(period.from) && !today.isAfter(period.to);

    final Widget rows;
    final String rowsState;
    if (list == null && kisti.hasError) {
      rowsState = 'error';
      rows = TabError(error: kisti.error!, onRetry: _refresh);
    } else if (list == null) {
      rowsState = 'loading';
      rows = const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: AppLoader()));
    } else {
      rowsState = 'data';
      rows = _rows(context, day, list);
    }

    return RefreshableList(stagger: true, onRefresh: _refresh, children: [
      _DayCard(
        day: day,
        round: _round,
        installment: _c.installment,
        summary: list,
        isToday: day == today,
        onPrev: day.isAfter(period.from) ? () => _goTo(DateTime(day.year, day.month, day.day - 1)) : null,
        onNext: day.isBefore(period.to) ? () => _goTo(DateTime(day.year, day.month, day.day + 1)) : null,
        onToday: inPeriod && day != today ? () => _goTo(today) : null,
        onHistory: () => showPaymentLogSheet(context, committeeId: _c.id, roundId: _round.id),
      ),
      ...selectionHeader(manage: _canManage, dueIds: dueIds),
      // Keyed by day, so another day's names cross-fade in.
      StateSwitcher(state: '$day:$rowsState', child: rows),
    ]);
  }

  Widget _rows(BuildContext context, DateTime day, List<DayKisti> list) {
    final p = context.palette;
    final owners = {for (final m in ref.watch(membersProvider(_c.id)).value ?? const <Member>[]) m.id: m.displayName};
    final myId = ref.watch(myMembershipProvider(_c.id)).value?.id;
    final manage = _canManage;
    final canEdit = manage && !_round.isDrawn;
    final groups = dueByFirstOfMember([for (final k in list) (shareId: k.shareId, memberId: k.memberId, paid: k.paid)]);

    return Column(children: [
      for (final k in list) ...[
        KistiNameRow(
          key: ValueKey(k.shareId),
          shareId: k.shareId,
          label: k.label,
          paid: k.paid,
          payment: k.payment,
          owner: owners[k.memberId],
          mine: k.memberId == myId,
          detail: Text(
            'kisti.daily.days'.tr(namedArgs: {'paid': kistiN(k.paidDays), 'total': kistiN(k.totalDays)}),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: k.paidDays >= k.totalDays ? p.primary : p.muted,
            ),
          ),
          selected: manage && !k.paid ? selectedShares.contains(k.shareId) : null,
          onTick: () => setState(
              () => selectedShares.contains(k.shareId) ? selectedShares.remove(k.shareId) : selectedShares.add(k.shareId)),
          memberAll: manage ? memberAllToggle(groups, k.shareId) : null,
          onAdd: manage && !k.paid ? () => _recordOne(day, k) : null,
          onChipTap: k.paid && k.payment != null
              ? () => showPaymentDetailSheet(
                    context,
                    item: ShareKisti(
                      shareId: k.shareId,
                      label: k.label,
                      memberId: k.memberId,
                      paid: true,
                      payment: k.payment,
                    ),
                    ownerName: owners[k.memberId],
                    canEdit: canEdit,
                    onEdit: () => editPayment(k.payment!, k.label),
                    onDelete: () => deletePayment(k.payment!, k.label),
                  )
              : null,
          onTap: () => _openCalendar(k),
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }
}

/// The chosen day with ‹ today › steps, the day's paid/total and the round's paid days.
class _DayCard extends StatelessWidget {
  const _DayCard({
    required this.day,
    required this.round,
    required this.installment,
    required this.summary,
    required this.isToday,
    required this.onPrev,
    required this.onNext,
    required this.onToday,
    required this.onHistory,
  });
  final DateTime day;
  final RoundLite round;
  final int installment;

  /// The day's names; null while they load.
  final List<DayKisti>? summary;
  final bool isToday;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onToday;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = Motion.of(context);
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final list = summary;
    final paid = list?.where((k) => k.paid).length ?? 0;
    final total = list?.length ?? 0;
    final paidDays = list?.fold<int>(0, (s, k) => s + k.paidDays) ?? 0;
    final allDays = list?.fold<int>(0, (s, k) => s + k.totalDays) ?? 0;
    final fraction = total == 0 ? 0.0 : paid / total;

    return SectionCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: m.fast,
              switchInCurve: MotionTokens.enter,
              switchOutCurve: MotionTokens.exit,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: AlignmentDirectional.centerStart, children: [...previous, ?current]),
              child: Text(
                dateLong(day, bangla: bangla),
                key: ValueKey(day),
                style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          CircleIconButton(
            key: const ValueKey('daily-prev'),
            icon: Icons.chevron_left_rounded,
            tooltip: 'kisti.daily.prevDay'.tr(),
            onPressed: onPrev,
          ),
          const SizedBox(width: 6),
          Pressable(
            key: const ValueKey('daily-today'),
            radius: 18,
            onTap: onToday,
            child: AnimatedContainer(
              duration: m.fast,
              curve: MotionTokens.enter,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isToday ? p.primary.withValues(alpha: 0.15) : p.fieldFill,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                'kisti.daily.today'.tr(),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isToday || onToday != null ? p.primary : p.muted,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          CircleIconButton(
            key: const ValueKey('daily-next'),
            icon: Icons.chevron_right_rounded,
            tooltip: 'kisti.daily.nextDay'.tr(),
            onPressed: onNext,
          ),
        ]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: CountUp(
              value: paid,
              builder: (_, v) => Text(
                'kisti.daily.dayPaid'.tr(namedArgs: {'n': n(v), 'total': n(total)}),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Pressable(
            key: const ValueKey('kisti-history'),
            radius: 18,
            onTap: onHistory,
            child: InsetBox(
              radius: 18,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.history_rounded, size: 16, color: p.primary),
                const SizedBox(width: 6),
                Text('kisti.history'.tr(),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.primary)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        // Track and fill; the fill grows from its old width to the new one.
        InsetBox(
          radius: 5,
          child: SizedBox(
            height: 10,
            width: double.infinity,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration: m.slow,
              curve: MotionTokens.enter,
              builder: (_, v, _) => FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: v.clamp(0, 1),
                child: DecoratedBox(
                  decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(5)),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'kisti.daily.roundTotal'.tr(namedArgs: {'paid': n(paidDays), 'total': n(allDays)}),
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.text, height: 1.4),
        ),
        Text(
          'kisti.daily.perDay'.tr(namedArgs: {'amount': money(installment, bangla: bangla)}),
          style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.4),
        ),
        if (round.isDrawn) ...[
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.lock_outline_rounded, size: 16, color: p.warning),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text('kisti.drawnLocked'.tr(), style: TextStyle(fontSize: 13, color: p.warning, height: 1.4)),
            ),
          ]),
        ],
      ]),
    );
  }
}
