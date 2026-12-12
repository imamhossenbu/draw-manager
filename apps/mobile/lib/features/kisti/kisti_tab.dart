import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../committees/providers.dart';
import '../draw/draw_logic.dart' show dhakaToday;
import 'daily_kisti_view.dart';
import 'kisti_models.dart';
import 'kisti_providers.dart';
import 'kisti_shared.dart';
import 'payment_log_sheet.dart';
import 'payment_sheet.dart';

/// The round to open on. A daily [committee] opens on the round whose period holds [today] (so a
/// late draw does not keep the tab on the previous round); otherwise, and when no period holds it,
/// the earliest round not drawn yet, or the last one when all are drawn.
RoundLite? defaultRound(List<RoundLite> rounds, {Committee? committee, DateTime? today}) {
  if (rounds.isEmpty) return null;
  final sorted = [...rounds]..sort((a, b) => a.number.compareTo(b.number));
  if (committee != null && committee.isDaily && today != null) {
    final day = DateTime(today.year, today.month, today.day);
    for (final r in sorted) {
      final RoundPeriod p;
      try {
        p = roundPeriodOf(committee, sorted, r.id);
      } on AppException {
        break; // not started, or a round without a date: fall back
      }
      if (!day.isBefore(p.from) && !day.isAfter(p.to)) return r;
    }
  }
  return sorted.firstWhere((r) => !r.isDrawn, orElse: () => sorted.last);
}

/// Who paid which round: a round picker, a paid/total header and one row per name.
class KistiTab extends ConsumerStatefulWidget {
  const KistiTab({super.key, required this.committee, required this.isManager, this.clock = DateTime.now});
  final Committee committee;
  final bool isManager;

  /// Injectable for tests; "today" is its Dhaka date.
  final DateTime Function() clock;

  @override
  ConsumerState<KistiTab> createState() => _KistiTabState();
}

class _KistiTabState extends ConsumerState<KistiTab> {
  String? _roundId;

  String get _cid => widget.committee.id;

  Future<void> _refreshRounds() async {
    ref
      ..invalidate(roundsProvider(_cid))
      ..invalidate(membersProvider(_cid));
    try {
      await Future.wait([ref.read(roundsProvider(_cid).future), ref.read(membersProvider(_cid).future)]);
    } catch (_) {
      /* the error state shows it */
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.committee.status == CommitteeStatus.setup) {
      return EmptyState(icon: Icons.payments_outlined, title: 'kisti.setupEmpty'.tr());
    }
    final rounds = ref.watch(roundsProvider(_cid));
    final members = ref.watch(membersProvider(_cid));
    final err = rounds.error ?? members.error;
    final loading = !rounds.hasValue || !members.hasValue;
    return StateSwitcher(
      state: err != null ? 'error' : (loading ? 'loading' : 'data'),
      child: err != null
          ? TabError(error: err, onRetry: _refreshRounds)
          : loading
          ? const SkeletonList(blocks: [40, 110, 64, 64, 64])
          : _content(rounds.requireValue, members.requireValue),
    );
  }

  Widget _content(List<RoundLite> rounds, List<Member> members) {
    final sorted = [...rounds]..sort((a, b) => a.number.compareTo(b.number));
    if (sorted.isEmpty) return EmptyState(icon: Icons.event_busy_outlined, title: 'kisti.noRounds'.tr());
    final selected = sorted.firstWhere(
      (r) => r.id == _roundId,
      orElse: () => defaultRound(sorted, committee: widget.committee, today: dhakaToday(widget.clock().toUtc()))!,
    );
    // Pinned once resolved, so a refresh that draws this round does not jump to the next one.
    _roundId ??= selected.id;
    return Column(
      children: [
        _RoundChips(rounds: sorted, selectedId: selected.id, onSelect: (r) => setState(() => _roundId = r.id)),
        Expanded(
          child: widget.committee.isDaily
              ? DailyKistiView(
                  key: ValueKey(selected.id),
                  committee: widget.committee,
                  round: selected,
                  isManager: widget.isManager,
                  clock: widget.clock,
                )
              : _RoundKisti(
                  // A fresh selection for every round.
                  key: ValueKey(selected.id),
                  committee: widget.committee,
                  round: selected,
                  members: members,
                  canManage: widget.isManager && !widget.committee.isBlocked,
                ),
        ),
      ],
    );
  }
}

/// Horizontally scrolling round chips; the selected pill slides to the chosen chip and the
/// row scrolls it into view.
class _RoundChips extends StatefulWidget {
  const _RoundChips({required this.rounds, required this.selectedId, required this.onSelect});
  final List<RoundLite> rounds;
  final String selectedId;
  final ValueChanged<RoundLite> onSelect;

  @override
  State<_RoundChips> createState() => _RoundChipsState();
}

class _RoundChipsState extends State<_RoundChips> {
  final _rowKey = GlobalKey();
  final _chipKeys = <String, GlobalKey>{};
  Rect? _pill;
  bool _scrolled = false;

  GlobalKey _keyFor(String id) => _chipKeys.putIfAbsent(id, GlobalKey.new);

  /// Places the pill under the selected chip (after layout, so a font or locale change that
  /// resizes the chips moves it too). [scroll] also brings the chip into view.
  void _measure({bool scroll = false}) {
    if (!mounted) return;
    final row = _rowKey.currentContext?.findRenderObject() as RenderBox?;
    final chipCtx = _keyFor(widget.selectedId).currentContext;
    final chip = chipCtx?.findRenderObject() as RenderBox?;
    if (row == null || chip == null || !row.hasSize || !chip.hasSize) return;
    final rect = chip.localToGlobal(Offset.zero, ancestor: row) & chip.size;
    if (rect != _pill) setState(() => _pill = rect);
    if (!scroll) return;
    Scrollable.ensureVisible(
      chipCtx!,
      alignment: 0.5,
      // The first time it jumps; later selections glide.
      duration: _scrolled ? Motion.of(context).normal : Duration.zero,
      curve: MotionTokens.enter,
    );
    _scrolled = true;
  }

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) => _measure(scroll: true));
  }

  @override
  void didUpdateWidget(_RoundChips old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _measure(scroll: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = Motion.of(context);
    final bangla = isBangla(context);
    final pill = _pill;
    SchedulerBinding.instance.addPostFrameCallback((_) => _measure());
    return SizedBox(
      height: 56,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
        child: Stack(
          key: _rowKey,
          children: [
            if (pill != null)
              AnimatedPositioned(
                // Appears in place the first time; slides on every later selection.
                duration: m.normal,
                curve: MotionTokens.enter,
                left: pill.left,
                top: pill.top,
                width: pill.width,
                height: pill.height,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: p.primary, borderRadius: BorderRadius.circular(20)),
                ),
              ),
            Row(
              children: [
                for (final r in widget.rounds) ...[
                  _chip(context, r, r.id == widget.selectedId, bangla, m),
                  if (r != widget.rounds.last) const SizedBox(width: 8),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, RoundLite r, bool selected, bool bangla, Motion m) {
    final p = context.palette;
    final color = selected ? p.onPrimary : p.text;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        key: _keyFor(r.id),
        behavior: HitTestBehavior.opaque,
        onTap: selected
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onSelect(r);
              },
        child: AnimatedContainer(
          duration: m.normal,
          curve: MotionTokens.enter,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            // Unselected chips sit in a faint well; the sliding pill paints the selected one.
            color: selected ? Colors.transparent : p.fieldFill,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedDefaultTextStyle(
                duration: m.normal,
                curve: MotionTokens.enter,
                style: TextStyle(
                  fontFamily: kFontFamily,
                  fontSize: 13.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
                child: Text('kisti.roundChip'.tr(namedArgs: {'n': ordinal(r.number, bangla: bangla)})),
              ),
              if (r.isDrawn) ...[
                const SizedBox(width: 4),
                Icon(Icons.check_circle_rounded, size: 14, color: selected ? p.onPrimary : p.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The selected round: header (paid/total, date, per-name instalment) and the names. With
/// [canManage], due names can be selected and recorded together, or one by one with details,
/// and paid ones changed or deleted (until the round is drawn).
class _RoundKisti extends ConsumerStatefulWidget {
  const _RoundKisti({
    super.key,
    required this.committee,
    required this.round,
    required this.members,
    required this.canManage,
  });
  final Committee committee;
  final RoundLite round;
  final List<Member> members;
  final bool canManage;

  @override
  ConsumerState<_RoundKisti> createState() => _RoundKistiState();
}

class _RoundKistiState extends ConsumerState<_RoundKisti> with KistiWriteFlows {
  Committee get _c => widget.committee;
  RoundLite get _round => widget.round;
  ({String committeeId, String roundId}) get _key => (committeeId: _c.id, roundId: _round.id);

  Future<void> _refresh() async {
    ref
      ..invalidate(roundKistiProvider(_key))
      ..invalidate(roundsProvider(_c.id))
      ..invalidate(membersProvider(_c.id));
    try {
      await ref.read(roundKistiProvider(_key).future);
    } catch (_) {
      /* the error state shows it */
    }
  }

  /// After a write: this round's names and the change history reload. (If the round was left
  /// meanwhile, both are auto-disposed and load fresh next time.)
  @override
  void written() {
    if (!mounted) return;
    ref
      ..invalidate(roundKistiProvider(_key))
      ..invalidate(paymentLogProvider(_c.id));
  }

  void _toggle(String shareId, bool on) =>
      setState(() => on ? selectedShares.add(shareId) : selectedShares.remove(shareId));

  Future<void> _recordSelected(List<String> shareIds) => recordSelectedFlow(
    shareIds,
    (form) => kistiRepo.recordBulk(roundId: _round.id, shareIds: shareIds, paidOn: form.paidOn, method: form.method),
  );

  Future<void> _recordOne(ShareKisti k) => recordOneFlow(
    k.shareId,
    k.label,
    (form) => kistiRepo.recordPayment(
      roundId: _round.id,
      shareId: k.shareId,
      paidOn: form.paidOn,
      method: form.method,
      txn: form.txn,
      note: form.note,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final kisti = ref.watch(roundKistiProvider(_key));
    final myId = ref.watch(myMembershipProvider(_c.id)).value?.id;
    final list = kisti.value;
    // Only names still due count; one paid meanwhile drops out of the selection.
    final dueIds = [
      for (final k in list ?? const <ShareKisti>[])
        if (!k.paid) k.shareId,
    ];
    final selected = [
      for (final id in dueIds)
        if (selectedShares.contains(id)) id,
    ];
    return Column(
      children: [
        Expanded(
          // Keyed by round so another round cross-fades in and staggers its own entry.
          child: StateSwitcher(
            state: '${_round.id}:${kisti.hasError ? 'error' : (kisti.hasValue ? 'data' : 'loading')}',
            child: kisti.hasError
                ? TabError(error: kisti.error!, onRetry: _refresh)
                : list != null
                ? _content(context, list, myId, dueIds)
                : const SkeletonList(blocks: [110, 64, 64, 64]),
          ),
        ),
        if (widget.canManage) selectionBar(selected, () => _recordSelected(selected)),
      ],
    );
  }

  Widget _content(BuildContext context, List<ShareKisti> list, String? myId, List<String> dueIds) {
    final owners = {for (final m in widget.members) m.id: m.displayName};
    final manage = widget.canManage;
    final canEdit = manage && !_round.isDrawn;
    final groups = dueByFirstOfMember([for (final k in list) (shareId: k.shareId, memberId: k.memberId, paid: k.paid)]);

    return RefreshableList(
      stagger: true,
      onRefresh: _refresh,
      children: [
        _Header(
          round: _round,
          installment: _c.installment,
          paid: list.where((k) => k.paid).length,
          total: list.length,
          onHistory: () => showPaymentLogSheet(context, committeeId: _c.id, roundId: _round.id),
        ),
        ...selectionHeader(manage: manage, dueIds: dueIds),
        for (final k in list) ...[
          KistiNameRow(
            key: ValueKey(k.shareId),
            shareId: k.shareId,
            label: k.label,
            paid: k.paid,
            payment: k.payment,
            owner: owners[k.memberId],
            mine: k.memberId == myId,
            selected: manage && !k.paid ? selectedShares.contains(k.shareId) : null,
            memberAll: manage ? memberAllToggle(groups, k.shareId) : null,
            onAdd: manage && !k.paid ? () => _recordOne(k) : null,
            onTap: k.paid && k.payment != null
                ? () => showPaymentDetailSheet(
                    context,
                    item: k,
                    ownerName: owners[k.memberId],
                    canEdit: canEdit,
                    onEdit: () => editPayment(k.payment!, k.label),
                    onDelete: () => deletePayment(k.payment!, k.label),
                  )
                : manage && !k.paid
                ? () => _toggle(k.shareId, !selectedShares.contains(k.shareId))
                : null,
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.round,
    required this.installment,
    required this.paid,
    required this.total,
    required this.onHistory,
  });
  final RoundLite round;
  final int installment;
  final int paid;
  final int total;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final m = Motion.of(context);
    final bangla = isBangla(context);
    String n(int v) => bangla ? bnDigits('$v') : '$v';
    final fraction = total == 0 ? 0.0 : paid / total;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: CountUp(
                  value: paid,
                  builder: (_, v) => Text(
                    'kisti.paidCount'.tr(namedArgs: {'paid': n(v), 'total': n(total)}),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_rounded, size: 16, color: p.primary),
                      const SizedBox(width: 6),
                      Text(
                        'kisti.history'.tr(),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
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
            [
              if (round.scheduledDate != null) dateLong(round.scheduledDate!, bangla: bangla),
              'kisti.perName'.tr(namedArgs: {'amount': money(installment, bangla: bangla)}),
            ].join(' · '),
            style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.4),
          ),
          if (round.isDrawn) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.lock_outline_rounded, size: 16, color: p.warning),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('kisti.drawnLocked'.tr(), style: TextStyle(fontSize: 13, color: p.warning, height: 1.4)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
