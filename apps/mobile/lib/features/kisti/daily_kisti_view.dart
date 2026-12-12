import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import '../draw/draw_logic.dart' show dhakaToday;
import 'kisti_models.dart';
import 'kisti_providers.dart';
import 'kisti_repository.dart';
import 'kisti_tab.dart' show KistiActionBar, KistiTextAction;
import 'payment_log_sheet.dart';
import 'payment_sheet.dart';
import 'share_days_sheet.dart';

/// The day a daily round opens on: [today] when it falls in [period], otherwise the period's last day.
DateTime defaultKistiDay(RoundPeriod period, DateTime today) =>
    today.isBefore(period.from) || today.isAfter(period.to) ? period.to : today;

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

class _DailyKistiViewState extends ConsumerState<DailyKistiView> {
  /// The chosen day (local midnight); null until the period is known.
  DateTime? _day;
  final _selected = <String>{};

  /// True while a sheet or write runs, so a double tap opens one sheet.
  bool _working = false;

  /// True while the bulk write is with the server (the bar's button spins).
  bool _saving = false;

  Committee get _c => widget.committee;
  RoundLite get _round => widget.round;
  bool get _canManage => widget.isManager && !_c.isBlocked;
  ({String committeeId, String roundId}) get _roundKey => (committeeId: _c.id, roundId: _round.id);
  KistiRepository get _repo => ref.read(kistiRepositoryProvider);
  DateTime _today() => dhakaToday(widget.clock().toUtc());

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
  void _written() {
    if (!mounted) return;
    ref
      ..invalidate(dayKistiProvider)
      ..invalidate(shareDaysProvider)
      ..invalidate(paymentLogProvider(_c.id));
  }

  /// Runs one flow at a time; a server error shows as a toast.
  Future<void> _guarded(Future<void> Function() flow) async {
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

  void _goTo(DateTime day) {
    HapticFeedback.selectionClick();
    setState(() {
      _day = day;
      // A tick means "this name, this day": a new day starts with none.
      _selected.clear();
    });
  }

  Future<void> _recordSelected(DateTime day, List<String> shareIds) => _guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.bulk'.tr(namedArgs: {'n': _n(shareIds.length)}),
          withDetails: false,
          today: _today(),
        );
        if (form == null || !mounted) return;
        setState(() => _saving = true);
        try {
          final count = await _repo.recordDayBulk(
            committeeId: _c.id,
            day: day,
            shareIds: shareIds,
            paidOn: form.paidOn,
            method: form.method,
          );
          _written();
          if (!mounted) return;
          setState(_selected.clear);
          // The server's count: names someone else recorded meanwhile are skipped.
          showOk(context, 'kisti.bulkDone'.tr(namedArgs: {'n': _n(count)}));
        } finally {
          if (mounted) setState(() => _saving = false);
        }
      });

  Future<void> _recordOne(DateTime day, DayKisti k) => _guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.record'.tr(namedArgs: {'label': k.label}),
          today: _today(),
        );
        if (form == null) return;
        await _repo.recordDays(
          shareId: k.shareId,
          from: day,
          to: day,
          paidOn: form.paidOn,
          method: form.method,
          txn: form.txn,
          note: form.note,
        );
        _written();
        if (mounted) setState(() => _selected.remove(k.shareId));
      });

  Future<void> _edit(PaymentInfo pay, String label) => _guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.edit'.tr(namedArgs: {'label': label}),
          existing: pay,
          today: _today(),
        );
        if (form == null) return;
        await _repo.updatePayment(
          paymentId: pay.id,
          paidOn: form.paidOn,
          method: form.method,
          txn: form.txn,
          note: form.note,
        );
        _written();
      });

  Future<void> _delete(PaymentInfo pay, String label) => _guarded(() async {
        final ok = await confirmDialog(
          context,
          title: 'kisti.deleteTitle'.tr(namedArgs: {'label': label}),
          body: 'kisti.deleteBody'.tr(),
          confirmLabel: 'kisti.delete'.tr(),
          danger: true,
        );
        if (!ok) return;
        await _repo.deletePayment(pay.id);
        _written();
      });

  Future<void> _openCalendar(DayKisti k) => _guarded(() => showShareDaysSheet(
        context,
        ref,
        committee: _c,
        round: _round,
        shareId: k.shareId,
        label: k.label,
        canWrite: _canManage,
        clock: widget.clock,
      ));

  String _n(int v) => isBangla(context) ? bnDigits('$v') : '$v';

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
      day = _day = _clamp(_day ?? defaultKistiDay(pv, _today()), pv);
      final kisti = ref.watch(dayKistiProvider((committeeId: _c.id, roundId: _round.id, day: day)));
      final list = kisti.value;
      // Only names still due count; one paid meanwhile drops out of the selection.
      final dueIds = [for (final k in list ?? const <DayKisti>[]) if (!k.paid) k.shareId];
      selected = [for (final id in dueIds) if (_selected.contains(id)) id];
      body = _content(context, pv, day, kisti, dueIds);
    }

    final m = Motion.of(context);
    final barDay = day;
    return Column(children: [
      Expanded(child: StateSwitcher(state: '${_round.id}:$state', child: body)),
      if (_canManage)
        AnimatedSwitcher(
          duration: m.normal,
          reverseDuration: m.fast,
          switchInCurve: MotionTokens.enter,
          switchOutCurve: MotionTokens.exit,
          transitionBuilder: (child, anim) => SizeTransition(
            sizeFactor: anim,
            alignment: Alignment.topCenter,
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: selected.isEmpty || barDay == null
              ? const SizedBox(key: ValueKey('no-bar'), width: double.infinity)
              : KistiActionBar(
                  key: const ValueKey('bar'),
                  label: 'kisti.recordN'.tr(namedArgs: {'n': _n(selected.length)}),
                  busy: _saving,
                  onRecord: () => _recordSelected(barDay, selected),
                ),
        ),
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
    final today = _today();
    final inPeriod = !today.isBefore(period.from) && !today.isAfter(period.to);
    final manage = _canManage;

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
      rows = _rows(context, day, list, dueIds);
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
      if (manage && dueIds.isNotEmpty) ...[
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (dueIds.any(_selected.contains))
            KistiTextAction(label: 'kisti.clearSelection'.tr(), onTap: () => setState(_selected.clear)),
          if (!dueIds.every(_selected.contains)) ...[
            const SizedBox(width: 8),
            KistiTextAction(label: 'kisti.selectAll'.tr(), onTap: () => setState(() => _selected.addAll(dueIds))),
          ],
        ]),
        const SizedBox(height: 4),
      ] else
        const SizedBox(height: 14),
      // Keyed by day, so another day's names cross-fade in.
      StateSwitcher(state: '$day:$rowsState', child: rows),
    ]);
  }

  Widget _rows(BuildContext context, DateTime day, List<DayKisti> list, List<String> dueIds) {
    final owners = {for (final m in ref.watch(membersProvider(_c.id)).value ?? const <Member>[]) m.id: m.displayName};
    final myId = ref.watch(myMembershipProvider(_c.id)).value?.id;
    final manage = _canManage;
    final canEdit = manage && !_round.isDrawn;
    // Each member's due names in list order; the "all" tick sits on the first of them.
    final dueByMember = <String, List<String>>{};
    for (final k in list) {
      if (!k.paid) (dueByMember[k.memberId] ??= []).add(k.shareId);
    }
    final firstDueOfMember = {for (final ids in dueByMember.values) ids.first};

    return Column(children: [
      for (final k in list) ...[
        _DayRow(
          key: ValueKey(k.shareId),
          item: k,
          owner: owners[k.memberId],
          mine: k.memberId == myId,
          selected: manage && !k.paid ? _selected.contains(k.shareId) : null,
          onTick: () => setState(() => _selected.contains(k.shareId) ? _selected.remove(k.shareId) : _selected.add(k.shareId)),
          memberAll: manage && !k.paid && firstDueOfMember.contains(k.shareId) && dueByMember[k.memberId]!.length > 1
              ? () {
                  final ids = dueByMember[k.memberId]!;
                  return ToggleRow(
                    label: 'kisti.selectMember'.tr(),
                    value: ids.every(_selected.contains),
                    onChanged: (v) => setState(() => v ? _selected.addAll(ids) : _selected.removeAll(ids)),
                  );
                }()
              : null,
          onAdd: manage && !k.paid ? () => _recordOne(day, k) : null,
          onPaidTap: k.paid && k.payment != null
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
                    onEdit: () => _edit(k.payment!, k.label),
                    onDelete: () => _delete(k.payment!, k.label),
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

/// One name on the chosen day: its paid days in the period and the day's paid/due chip.
/// Tapping the row opens the name's calendar; the tick (manager, due) selects it; the paid chip
/// opens the payment's details.
class _DayRow extends StatelessWidget {
  const _DayRow({
    super.key,
    required this.item,
    required this.owner,
    required this.mine,
    required this.onTap,
    required this.onTick,
    this.selected,
    this.memberAll,
    this.onAdd,
    this.onPaidTap,
  });
  final DayKisti item;
  final String? owner;
  final bool mine;
  final VoidCallback onTap;
  final VoidCallback onTick;

  /// Non-null when the row can be ticked (a due name, for a manager).
  final bool? selected;

  /// The "all of this member's names" tick, on the member's first due row.
  final Widget? memberAll;
  final VoidCallback? onAdd;
  final VoidCallback? onPaidTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final pay = item.payment;
    final chipText = !item.paid
        ? 'kisti.due'.tr()
        : pay == null
            ? 'kisti.paid'.tr()
            : ['kisti.paid'.tr(), dateShort(pay.paidOn, bangla: bangla), pay.method.labelKey.tr()].join(' · ');
    final tone = item.paid ? p.primary : p.danger;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Text(chipText, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tone)),
    );

    return SoftCard(
      width: double.infinity,
      onTap: onTap,
      animate: true,
      ring: selected == true ? p.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(children: [
        if (selected != null)
          Semantics(
            checked: selected,
            child: Pressable(
              key: ValueKey('daily-tick-${item.shareId}'),
              radius: 12,
              onTap: onTick,
              child: Padding(padding: const EdgeInsets.all(6), child: CheckMark(on: selected!)),
            ),
          )
        else
          const SizedBox(width: 4),
        const SizedBox(width: 6),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              ),
              if (mine)
                Container(
                  margin: const EdgeInsetsDirectional.only(start: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration:
                      BoxDecoration(color: p.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                  child: Text('kisti.mine'.tr(), style: TextStyle(fontSize: 11, color: p.primary)),
                ),
            ]),
            if (owner != null && owner!.isNotEmpty)
              Text(owner!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: p.muted)),
            Text(
              'kisti.daily.days'.tr(namedArgs: {'paid': n(item.paidDays), 'total': n(item.totalDays)}),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: item.paidDays >= item.totalDays ? p.primary : p.muted,
              ),
            ),
            ?memberAll,
          ]),
        ),
        const SizedBox(width: 10),
        onPaidTap == null ? chip : Pressable(radius: 20, onTap: onPaidTap, child: chip),
        if (onAdd != null) ...[
          const SizedBox(width: 6),
          Semantics(
            button: true,
            label: 'kisti.recordOne'.tr(),
            child: Pressable(
              key: ValueKey('kisti-add-${item.shareId}'),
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
      ]),
    );
  }
}
