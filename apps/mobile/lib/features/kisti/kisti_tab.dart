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
import '../draw/draw_logic.dart';
import 'kisti_models.dart';
import 'kisti_providers.dart';
import 'kisti_repository.dart';
import 'daily_kisti_view.dart';
import 'payment_log_sheet.dart';
import 'payment_sheet.dart';

/// The round to open on: the earliest one not drawn yet, or the last one when all are drawn.
RoundLite? defaultRound(List<RoundLite> rounds) {
  if (rounds.isEmpty) return null;
  final sorted = [...rounds]..sort((a, b) => a.number.compareTo(b.number));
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
    } catch (_) {/* the error state shows it */}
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
    final selected = sorted.firstWhere((r) => r.id == _roundId, orElse: () => defaultRound(sorted)!);
    // Pinned once resolved, so a refresh that draws this round does not jump to the next one.
    _roundId ??= selected.id;
    return Column(children: [
      _RoundChips(
        rounds: sorted,
        selectedId: selected.id,
        onSelect: (r) => setState(() => _roundId = r.id),
      ),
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
    ]);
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
        child: Stack(key: _rowKey, children: [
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
          Row(children: [
            for (final r in widget.rounds) ...[
              _chip(context, r, r.id == widget.selectedId, bangla, m),
              if (r != widget.rounds.last) const SizedBox(width: 8),
            ],
          ]),
        ]),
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
          child: Row(mainAxisSize: MainAxisSize.min, children: [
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
          ]),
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

class _RoundKistiState extends ConsumerState<_RoundKisti> {
  final _selected = <String>{};

  /// True while a sheet or write runs, so a double tap opens one sheet.
  bool _working = false;

  /// True while the bulk write is with the server (the bar's button spins).
  bool _saving = false;

  Committee get _c => widget.committee;
  RoundLite get _round => widget.round;
  ({String committeeId, String roundId}) get _key => (committeeId: _c.id, roundId: _round.id);
  KistiRepository get _repo => ref.read(kistiRepositoryProvider);

  Future<void> _refresh() async {
    ref
      ..invalidate(roundKistiProvider(_key))
      ..invalidate(roundsProvider(_c.id))
      ..invalidate(membersProvider(_c.id));
    try {
      await ref.read(roundKistiProvider(_key).future);
    } catch (_) {/* the error state shows it */}
  }

  /// After a write: this round's names and the change history reload. (If the round was left
  /// meanwhile, both are auto-disposed and load fresh next time.)
  void _written() {
    if (!mounted) return;
    ref
      ..invalidate(roundKistiProvider(_key))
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

  void _toggle(String shareId, bool on) => setState(() => on ? _selected.add(shareId) : _selected.remove(shareId));

  Future<void> _recordSelected(List<String> shareIds) => _guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.bulk'.tr(namedArgs: {'n': _n(shareIds.length)}),
          withDetails: false,
          today: dhakaToday(DateTime.now().toUtc()),
        );
        if (form == null || !mounted) return;
        setState(() => _saving = true);
        try {
          final count = await _repo.recordBulk(
            roundId: _round.id,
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

  Future<void> _recordOne(ShareKisti k) => _guarded(() async {
        final form = await showPaymentSheet(
          context,
          title: 'kisti.sheet.record'.tr(namedArgs: {'label': k.label}),
          today: dhakaToday(DateTime.now().toUtc()),
        );
        if (form == null) return;
        await _repo.recordPayment(
          roundId: _round.id,
          shareId: k.shareId,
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
          today: dhakaToday(DateTime.now().toUtc()),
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

  String _n(int v) => isBangla(context) ? bnDigits('$v') : '$v';

  @override
  Widget build(BuildContext context) {
    final kisti = ref.watch(roundKistiProvider(_key));
    final myId = ref.watch(myMembershipProvider(_c.id)).value?.id;
    final list = kisti.value;
    // Only names still due count; one paid meanwhile drops out of the selection.
    final dueIds = [for (final k in list ?? const <ShareKisti>[]) if (!k.paid) k.shareId];
    final selected = [for (final id in dueIds) if (_selected.contains(id)) id];
    final m = Motion.of(context);
    return Column(children: [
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
      if (widget.canManage)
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
          child: selected.isEmpty
              ? const SizedBox(key: ValueKey('no-bar'), width: double.infinity)
              : KistiActionBar(
                  key: const ValueKey('bar'),
                  label: 'kisti.recordN'.tr(namedArgs: {'n': _n(selected.length)}),
                  busy: _saving,
                  onRecord: () => _recordSelected(selected),
                ),
        ),
    ]);
  }

  Widget _content(BuildContext context, List<ShareKisti> list, String? myId, List<String> dueIds) {
    final owners = {for (final m in widget.members) m.id: m.displayName};
    final manage = widget.canManage;
    final canEdit = manage && !_round.isDrawn;
    final allSelected = dueIds.isNotEmpty && dueIds.every(_selected.contains);
    final anySelected = dueIds.any(_selected.contains);
    // Each member's due names in list order; the "all" tick sits on the first of them.
    final dueByMember = <String, List<String>>{};
    for (final k in list) {
      if (!k.paid) (dueByMember[k.memberId] ??= []).add(k.shareId);
    }
    final firstDueOfMember = {for (final ids in dueByMember.values) ids.first};

    return RefreshableList(stagger: true, onRefresh: _refresh, children: [
      _Header(
        round: _round,
        installment: _c.installment,
        paid: list.where((k) => k.paid).length,
        total: list.length,
        onHistory: () => showPaymentLogSheet(context, committeeId: _c.id, roundId: _round.id),
      ),
      if (manage && dueIds.isNotEmpty) ...[
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (anySelected)
            KistiTextAction(label: 'kisti.clearSelection'.tr(), onTap: () => setState(_selected.clear)),
          if (!allSelected) ...[
            const SizedBox(width: 8),
            KistiTextAction(label: 'kisti.selectAll'.tr(), onTap: () => setState(() => _selected.addAll(dueIds))),
          ],
        ]),
        const SizedBox(height: 4),
      ] else
        const SizedBox(height: 14),
      for (final k in list) ...[
        _ShareRow(
          key: ValueKey(k.shareId),
          item: k,
          owner: owners[k.memberId],
          mine: k.memberId == myId,
          selected: manage && !k.paid ? _selected.contains(k.shareId) : null,
          memberAll: manage && !k.paid && firstDueOfMember.contains(k.shareId) && dueByMember[k.memberId]!.length > 1
              ? () {
                  final ids = dueByMember[k.memberId]!;
                  final on = ids.every(_selected.contains);
                  return ToggleRow(
                    label: 'kisti.selectMember'.tr(),
                    value: on,
                    onChanged: (v) => setState(() => v ? _selected.addAll(ids) : _selected.removeAll(ids)),
                  );
                }()
              : null,
          onAdd: manage && !k.paid ? () => _recordOne(k) : null,
          onTap: k.paid && k.payment != null
              ? () => showPaymentDetailSheet(
                    context,
                    item: k,
                    ownerName: owners[k.memberId],
                    canEdit: canEdit,
                    onEdit: () => _edit(k.payment!, k.label),
                    onDelete: () => _delete(k.payment!, k.label),
                  )
              : manage && !k.paid
                  ? () => _toggle(k.shareId, !_selected.contains(k.shareId))
                  : null,
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }
}

/// A small primary text action (select all / clear).
class KistiTextAction extends StatelessWidget {
  const KistiTextAction({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Pressable(
        radius: 16,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(label,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: context.palette.primary)),
        ),
      );
}

/// Sticks under the list while names are selected: one button records them all. It spins
/// (and ignores taps) while [busy].
class KistiActionBar extends StatelessWidget {
  const KistiActionBar({super.key, required this.label, required this.busy, required this.onRecord});
  final String label;
  final bool busy;
  final VoidCallback onRecord;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SoftCard(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          child: SafeArea(
            top: false,
            child: FilledButton(
              onPressed: busy ? null : onRecord,
              child: busy ? AppLoader(size: 22, stroke: 2.6, color: context.palette.primary) : Text(label),
            ),
          ),
        ),
      );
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
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          [
            if (round.scheduledDate != null) dateLong(round.scheduledDate!, bangla: bangla),
            'kisti.perName'.tr(namedArgs: {'amount': money(installment, bangla: bangla)}),
          ].join(' · '),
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

class _ShareRow extends StatelessWidget {
  const _ShareRow({
    super.key,
    required this.item,
    required this.owner,
    required this.mine,
    required this.onTap,
    this.selected,
    this.memberAll,
    this.onAdd,
  });
  final ShareKisti item;
  final String? owner;
  final bool mine;
  final VoidCallback? onTap;

  /// Non-null when the row can be selected (a due name, for a manager).
  final bool? selected;

  /// The "all of this member's names" tick, on the member's first row.
  final Widget? memberAll;

  /// Opens the full record sheet for this name.
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final pay = item.payment;
    final chipText = !item.paid
        ? 'kisti.due'.tr()
        : pay == null
            ? 'kisti.paid'.tr()
            : [
                'kisti.paid'.tr(),
                dateShort(pay.paidOn, bangla: bangla),
                pay.method.labelKey.tr(),
              ].join(' · ');
    final tone = item.paid ? p.primary : p.danger;

    return SoftCard(
      width: double.infinity,
      onTap: onTap,
      animate: true,
      ring: selected == true ? p.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        if (selected != null) ...[
          CheckMark(on: selected!),
          const SizedBox(width: 12),
        ],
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
            ?memberAll,
          ]),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
          child: Text(chipText, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tone)),
        ),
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
