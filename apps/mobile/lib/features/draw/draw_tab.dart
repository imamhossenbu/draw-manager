import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/errors.dart';
import '../../core/fmt.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../committees/committee_models.dart';
import '../committees/committee_repository.dart' show compareShareLabels;
import '../committees/providers.dart';
import '../kisti/kisti_models.dart';
import 'donut_wheel.dart';
import 'draw_logic.dart';
import 'draw_models.dart';
import 'draw_providers.dart';

/// A share's label and its owner's name.
typedef ShareName = ({String label, String owner});

Map<String, ShareName> _shareNames(List<Member> members) => {
      for (final m in members)
        for (final s in m.shares) s.id: (label: s.label, owner: m.displayName),
    };

/// Wheel slices for [ids] in label order; [unpaid] ids get the red edge.
List<WheelSegment> _segmentsOf(Iterable<String> ids, Map<String, ShareName> names, {Set<String> unpaid = const {}}) =>
    [
      for (final id in ids) WheelSegment(shareId: id, label: names[id]?.label ?? '–', unpaid: unpaid.contains(id)),
    ]..sort((a, b) => compareShareLabels(a.label, b.label));

/// A draw on the wheel: asked of the server ([winner] null), spinning, or stopped. Its slices
/// are frozen when it starts, so a refresh never changes them; while it is set the card stays on
/// its round and shows no winner until the wheel has stopped.
class _Spin {
  _Spin(this.roundId, this.segments, [this.winner]);
  final String roundId;
  final List<WheelSegment> segments;
  String? winner;
  bool stopped = false;
}

/// The draw tab: the round up next (or just drawn) on the donut wheel, the manager's spin
/// button, live spins from other phones, and the list of every draw with a replay.
class DrawTab extends ConsumerStatefulWidget {
  const DrawTab({
    super.key,
    required this.committee,
    required this.isManager,
    @visibleForTesting this.wheelController,
  });
  final Committee committee;
  final bool isManager;
  final WheelSpinnerController? wheelController;

  @override
  ConsumerState<DrawTab> createState() => _DrawTabState();
}

class _DrawTabState extends ConsumerState<DrawTab> with WidgetsBindingObserver {
  late final WheelSpinnerController _wheel = widget.wheelController ?? WheelSpinnerController();

  /// The Realtime channel; open only while this tab is on screen and the app is in front.
  ProviderSubscription<AsyncValue<RoundUpdate>>? _live;

  _Spin? _spin;

  /// The round this phone drew (its Realtime echo is ignored).
  String? _ownDraw;

  /// An upcoming round the user tapped in the list, shown in the top card.
  String? _selectedId;

  String get _cid => widget.committee.id;
  bool get _setup => widget.committee.status == CommitteeStatus.setup;
  bool get _spinning => _spin != null && !_spin!.stopped;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The rounds are read again once the channel has joined (RoundsJoined).
    _open();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached:
        _close();
      case AppLifecycleState.resumed:
        // Reopens; the rounds are read again when it has joined (events sent meanwhile are lost).
        if (_live == null) _open();
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _open() {
    if (_live != null || _setup) return;
    _live = ref.listenManual<AsyncValue<RoundUpdate>>(roundUpdatesProvider(_cid), (_, next) {
      if (next is! AsyncData<RoundUpdate>) return;
      switch (next.value) {
        // Joined (first time, after resume, or a rejoin): what changed before it was not sent.
        case RoundsJoined():
          _refresh();
        case RoundChanged(:final round):
          _onLive(round);
      }
    });
  }

  void _close() {
    _live?.close();
    _live = null;
  }

  /// Reads the rounds again, and the committee too: the last draw finishes it, a cancel reopens it.
  void _refresh() {
    if (!mounted) return;
    ref
      ..invalidate(committeeProvider(_cid))
      ..invalidate(roundsProvider(_cid))
      ..invalidate(cancelledDrawsProvider(_cid))
      ..invalidate(drawPreviewProvider);
  }

  Future<void> _pullRefresh() async {
    _refresh();
    ref.invalidate(membersProvider(_cid));
    try {
      await Future.wait([ref.read(roundsProvider(_cid).future), ref.read(membersProvider(_cid).future)]);
    } catch (_) {/* the error state shows it */}
  }

  /// A round changed on the server (any phone, including this one).
  void _onLive(RoundLite r) {
    final before = ref.read(roundsProvider(_cid)).value;
    final prev = before?.where((x) => x.id == r.id).firstOrNull;
    final pending = _spin?.roundId == r.id && _spin!.winner == null;
    // This phone's own draw, still waiting for the rpc: the spin refreshes once it stops.
    if (pending) return;
    if (prev != null && !prev.isDrawn && r.isDrawn && r.winnerShareId != null) {
      final own = _ownDraw == r.id;
      // Started before the refresh drops the preview it reads.
      if (!own && !_spinning && currentRound(before!)?.id == r.id) _liveSpin(r);
    } else if (prev != null && prev.isDrawn && !r.isDrawn) {
      if (_ownDraw == r.id) _ownDraw = null;
      if (_spin?.roundId == r.id && !_spinning) setState(() => _spin = null);
      showInfo(context, 'draw.cancelledToast'.tr());
    }
    _refresh();
  }

  /// Another phone drew: spin the names the server drew from to its winner.
  void _liveSpin(RoundLite r) {
    final names = _shareNames(ref.read(membersProvider(_cid)).value ?? const []);
    final unpaid = {
      for (final e in ref.read(drawPreviewProvider(r.id)).value ?? const <PoolEntry>[])
        if (e.unpaid) e.shareId,
    };
    final spin = _Spin(r.id, _segmentsOf(r.eligibleShareIds, names, unpaid: unpaid), r.winnerShareId!);
    setState(() {
      _selectedId = null;
      _spin = spin;
    });
    _run(spin);
  }

  /// The manager's draw: the wheel holds its names while the server picks, then spins to the pick.
  Future<void> _draw(RoundLite round, List<WheelSegment> segments) async {
    if (_spin != null && !_spin!.stopped) return;
    final spin = _Spin(round.id, segments);
    setState(() {
      _selectedId = null;
      _spin = spin;
    });
    try {
      spin.winner = await ref.read(drawRepositoryProvider).drawRound(round.id);
      _ownDraw = round.id;
    } catch (e) {
      if (mounted && identical(_spin, spin)) setState(() => _spin = null);
      _refresh();
      if (mounted) showError(context, friendlyError(e));
      return;
    }
    if (!mounted || !identical(_spin, spin)) return;
    await _run(spin);
  }

  /// Spins once the frozen slices are on the wheel; the result shows when it stops.
  Future<void> _run(_Spin spin) async {
    await SchedulerBinding.instance.endOfFrame;
    if (!mounted || !identical(_spin, spin)) return;
    await _wheel.spinTo(spin.winner!);
    _stopped(spin);
  }

  void _stopped(_Spin spin) {
    if (!mounted || spin.stopped || !identical(_spin, spin)) return;
    setState(() => spin.stopped = true);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (_setup) return EmptyState(icon: Icons.casino_outlined, title: 'draw.setupEmpty'.tr());
    final rounds = ref.watch(roundsProvider(_cid));
    final members = ref.watch(membersProvider(_cid));
    // A value already shown wins over a failed refresh, so a spin is never torn down.
    final err = rounds.hasValue && members.hasValue ? null : (rounds.error ?? members.error);
    final loading = !rounds.hasValue || !members.hasValue;
    return StateSwitcher(
      state: err != null ? 'error' : (loading ? 'loading' : 'data'),
      child: err != null
          ? TabError(error: err, onRetry: _pullRefresh)
          : loading
              ? const SkeletonList(blocks: [380, 64, 64, 64])
              : _content(rounds.requireValue, members.requireValue),
    );
  }

  Widget _content(List<RoundLite> rounds, List<Member> members) {
    final sorted = [...rounds]..sort((a, b) => a.number.compareTo(b.number));
    if (sorted.isEmpty) return EmptyState(icon: Icons.event_busy_outlined, title: 'draw.noRounds'.tr());
    final names = _shareNames(members);
    final shareCount = names.length;
    final cancelled = ref.watch(cancelledDrawsProvider(_cid)).value ?? const <CancelledDraw>[];
    final nowUtc = DateTime.now().toUtc();
    final today = dhakaToday(nowUtc);
    final current = currentRound(sorted);
    final spin = _spin;
    RoundLite? byId(String? id) => sorted.where((r) => r.id == id).firstOrNull;

    RoundLite? focus = spin != null ? byId(spin.roundId) : null;
    focus ??= byId(_selectedId)?.isDrawn == false ? byId(_selectedId) : null;
    if (focus == null) {
      final drawn = sorted.where((r) => r.isDrawn).toList();
      final last = drawn.isEmpty ? null : drawn.last;
      final at = last?.drawnAt;
      final fresh = at != null && nowUtc.difference(at) < const Duration(hours: 24);
      final due = current != null && !(current.scheduledDate?.isAfter(today) ?? false);
      // A draw from the last day stays on top until the next one is due.
      focus = fresh && !due ? last : (current ?? last);
    }
    final finished = widget.committee.status == CommitteeStatus.finished || current == null;
    final showWheel = spin != null || !finished;
    final showResult = focus != null && focus.isDrawn && (spin == null || spin.stopped);

    return RefreshableList(stagger: true, onRefresh: _pullRefresh, children: [
      if (showWheel && focus != null)
        _RoundCard(
          key: ValueKey('card-${focus.id}'),
          round: focus,
          wheel: _wheelFor(focus, sorted, names, today, shareCount),
          pot: focus.pot ?? widget.committee.installment * shareCount,
          today: today,
        )
      else
        const _AllDoneCard(),
      if (showResult) ...[
        const SizedBox(height: 14),
        _ResultCard(
          key: ValueKey('result-${focus.id}'),
          round: focus,
          winner: names[spin?.winner ?? focus.winnerShareId],
          pot: focus.pot ?? widget.committee.installment * shareCount,
        ),
      ],
      const SizedBox(height: 22),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 10),
        child: Text('draw.listTitle'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      for (final r in sorted) ...[
        _RoundRow(
          key: ValueKey('row-${r.id}'),
          round: r,
          names: names,
          cancelled: [for (final c in cancelled) if (c.roundId == r.id) c],
          focused: showWheel && r.id == focus?.id,
          onTap: r.isDrawn || _spinning
              ? null
              : () => setState(() {
                    // A finished spin lets go of the card; tapping the shown round again goes back.
                    _spin = null;
                    _selectedId = showWheel && r.id == focus?.id ? null : r.id;
                  }),
          onReplay: r.isDrawn && r.winnerShareId != null && r.eligibleShareIds.isNotEmpty
              ? () => _replay(r, names, r.pot ?? widget.committee.installment * shareCount)
              : null,
        ),
        const SizedBox(height: 10),
      ],
    ]);
  }

  /// The wheel and what goes with it for [round]: frozen slices while a spin is on, the drawn
  /// names at rest on the winner once drawn, the preview's names before.
  Widget _wheelFor(RoundLite round, List<RoundLite> rounds, Map<String, ShareName> names, DateTime today,
      int shareCount) {
    final spin = _spin?.roundId == round.id ? _spin : null;
    final List<WheelSegment> segments;
    var outside = const <String>[];
    if (spin != null) {
      segments = spin.segments;
    } else if (round.isDrawn) {
      segments = _segmentsOf(round.eligibleShareIds, names);
    } else {
      final preview = ref.watch(drawPreviewProvider(round.id));
      final pool = preview.value;
      if (pool == null) {
        return preview.hasError
            ? TabError(error: preview.error!, onRetry: () => ref.invalidate(drawPreviewProvider(round.id)))
            : const SizedBox(height: 300, child: Center(child: AppLoader()));
      }
      segments = [
        for (final e in pool)
          if (e.eligible) WheelSegment(shareId: e.shareId, label: e.label, unpaid: e.unpaid),
      ];
      outside = [for (final e in pool) if (!e.eligible) e.label];
    }

    final canDraw = widget.isManager && !widget.committee.isBlocked && !round.isDrawn && spin == null;
    final gate = canDraw
        ? drawGate(
            round: round,
            rounds: rounds,
            status: widget.committee.status,
            blocked: widget.committee.isBlocked,
            eligibleCount: segments.length,
            today: today,
          )
        : null;
    final p = context.palette;
    final m = Motion.of(context);
    final bangla = isBangla(context);
    final small = TextStyle(fontSize: 13, color: p.muted, height: 1.4);

    return Column(children: [
      WheelSpinner(
        key: ValueKey('wheel-${round.id}'),
        segments: segments,
        seed: round.id,
        restingWinner: spin == null && round.isDrawn ? round.winnerShareId : null,
        controller: _wheel,
        onStopped: (_) {
          final s = _spin;
          if (s != null) _stopped(s);
        },
      ),
      const SizedBox(height: 12),
      AnimatedSwitcher(
        duration: m.fast,
        child: Text(
          key: ValueKey(_spinning),
          _spinning
              ? 'draw.spinning'.tr()
              : 'draw.onWheel'.tr(namedArgs: {'n': bangla ? bnDigits('${segments.length}') : '${segments.length}'}),
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _spinning ? p.primary : p.muted),
        ),
      ),
      if (outside.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('draw.excluded'.tr(namedArgs: {'names': outside.join(', ')}),
            textAlign: TextAlign.center, style: small.copyWith(color: p.danger)),
      ],
      if (segments.any((s) => s.unpaid)) ...[
        const SizedBox(height: 8),
        Text('draw.unpaidWarn'.tr(), textAlign: TextAlign.center, style: small.copyWith(color: p.danger)),
      ],
      if (gate != null) ...[
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            key: ValueKey('spin-${round.id}'),
            label: 'draw.spin'.tr(),
            onPressed: gate == DrawGate.ready ? () => _draw(round, segments) : null,
          ),
        ),
        if (gate != DrawGate.ready) ...[
          const SizedBox(height: 8),
          Text(gate.reasonKey.tr(), textAlign: TextAlign.center, style: small),
        ],
      ],
    ]);
  }

  void _replay(RoundLite round, Map<String, ShareName> names, int pot) => showAppSheet<void>(
        context,
        builder: (_) => _ReplaySheet(
          round: round,
          segments: _segmentsOf(round.eligibleShareIds, names),
          winner: names[round.winnerShareId],
          pot: pot,
        ),
      );
}

String _n(BuildContext context, int v) => isBangla(context) ? bnDigits('$v') : '$v';

/// The top card: which draw, when, how much, and the wheel.
class _RoundCard extends StatelessWidget {
  const _RoundCard({super.key, required this.round, required this.wheel, required this.pot, required this.today});
  final RoundLite round;
  final Widget wheel;
  final int pot;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final date = round.scheduledDate;
    String? when;
    if (!round.isDrawn && date != null) {
      final days = DateTime.utc(date.year, date.month, date.day)
          .difference(DateTime.utc(today.year, today.month, today.day))
          .inDays;
      when = days == 0
          ? 'draw.today'.tr()
          : days > 0
              ? 'draw.daysLeft'.tr(namedArgs: {'n': _n(context, days)})
              : 'draw.daysLate'.tr(namedArgs: {'n': _n(context, -days)});
    }
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('draw.roundTitle'.tr(namedArgs: {'n': ordinal(round.number, bangla: bangla)}),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
              if (date != null)
                Text(dateLong(date, bangla: bangla), style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.4)),
            ]),
          ),
          if (when != null) _Chip(text: when, tone: p.primary),
        ]),
        const SizedBox(height: 10),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Text('draw.pot'.tr(namedArgs: {'amount': money(pot, bangla: bangla)}),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.text)),
        ),
        const SizedBox(height: 16),
        wheel,
      ]),
    );
  }
}

/// Who won and how much, with a small pop when it appears.
class _ResultCard extends StatelessWidget {
  const _ResultCard({super.key, required this.round, required this.winner, required this.pot});
  final RoundLite round;
  final ShareName? winner;
  final int pot;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.85, end: 1),
      duration: Motion.of(context).slow,
      curve: MotionTokens.emphasis,
      builder: (_, v, child) => Opacity(
        opacity: ((v - 0.85) / 0.15).clamp(0.0, 1.0),
        child: Transform.scale(scale: v, child: child),
      ),
      child: SectionCard(
        child: Row(children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: p.primary.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(Icons.emoji_events_rounded, color: p.primary, size: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('draw.resultTitle'.tr(namedArgs: {'n': ordinal(round.number, bangla: bangla)}),
                  style: TextStyle(fontSize: 13, color: p.muted)),
              const SizedBox(height: 2),
              Text(
                'draw.won'.tr(namedArgs: {'label': winner?.label ?? '–', 'amount': money(pot, bangla: bangla)}),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, height: 1.3),
              ),
              if (winner != null && winner!.owner.isNotEmpty)
                Text(winner!.owner, style: TextStyle(fontSize: 13.5, color: p.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _AllDoneCard extends StatelessWidget {
  const _AllDoneCard();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      child: Column(children: [
        Icon(Icons.verified_rounded, size: 44, color: p.primary),
        const SizedBox(height: 12),
        Text('draw.allDone'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text('draw.allDoneBody'.tr(), textAlign: TextAlign.center, style: TextStyle(color: p.muted, height: 1.5)),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.tone});
  final String text;
  final Color tone;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: tone.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: tone)),
      );
}

/// One draw in the list: number, date, state, winner, payout, cancelled draws and a replay.
class _RoundRow extends StatelessWidget {
  const _RoundRow({
    super.key,
    required this.round,
    required this.names,
    required this.cancelled,
    required this.focused,
    required this.onTap,
    required this.onReplay,
  });
  final RoundLite round;
  final Map<String, ShareName> names;
  final List<CancelledDraw> cancelled;
  final bool focused;
  final VoidCallback? onTap;
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    final winner = names[round.winnerShareId];
    final paidOn = round.payoutGivenAt;
    final method = PayMethod.parse(round.payoutMethod);
    return SoftCard(
      width: double.infinity,
      onTap: onTap,
      animate: true,
      ring: focused ? p.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('draw.roundTitle'.tr(namedArgs: {'n': ordinal(round.number, bangla: bangla)}),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
          _Chip(
            text: round.isDrawn ? 'draw.status.drawn'.tr() : 'draw.status.upcoming'.tr(),
            tone: round.isDrawn ? p.primary : p.muted,
          ),
        ]),
        if (round.scheduledDate != null)
          Text(dateLong(round.scheduledDate!, bangla: bangla), style: TextStyle(fontSize: 13, color: p.muted)),
        if (round.isDrawn && winner != null) ...[
          const SizedBox(height: 6),
          Text(
            [winner.label, if (winner.owner.isNotEmpty) winner.owner].join(' · '),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ],
        if (paidOn != null) ...[
          const SizedBox(height: 6),
          _Chip(
            text: [
              'draw.paidOut'.tr(),
              dateShort(paidOn.toLocal(), bangla: bangla),
              if (method != null) method.labelKey.tr(),
            ].join(' · '),
            tone: p.primary,
          ),
        ],
        for (final c in cancelled) ...[
          const SizedBox(height: 6),
          Text(
            'draw.cancelledLine'.tr(namedArgs: {'label': names[c.winnerShareId]?.label ?? '–', 'reason': c.reason}),
            style: TextStyle(fontSize: 13, color: p.warning, height: 1.4),
          ),
        ],
        if (onReplay != null) ...[
          const SizedBox(height: 8),
          Pressable(
            radius: 16,
            onTap: onReplay!,
            child: InsetBox(
              radius: 16,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.replay_rounded, size: 16, color: p.primary),
                const SizedBox(width: 6),
                Text('draw.replay'.tr(),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.primary)),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}

/// "Watch again": a fresh wheel with the names that were drawn from, spinning to the winner.
class _ReplaySheet extends StatefulWidget {
  const _ReplaySheet({required this.round, required this.segments, required this.winner, required this.pot});
  final RoundLite round;
  final List<WheelSegment> segments;
  final ShareName? winner;
  final int pot;

  @override
  State<_ReplaySheet> createState() => _ReplaySheetState();
}

class _ReplaySheetState extends State<_ReplaySheet> {
  final _wheel = WheelSpinnerController();
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addPostFrameCallback((_) async {
      final winner = widget.round.winnerShareId;
      if (!mounted || winner == null) return;
      await _wheel.spinTo(winner);
      if (mounted) setState(() => _stopped = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final bangla = isBangla(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('draw.resultTitle'.tr(namedArgs: {'n': ordinal(widget.round.number, bangla: bangla)}),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        WheelSpinner(segments: widget.segments, seed: widget.round.id, controller: _wheel),
        const SizedBox(height: 16),
        AnimatedOpacity(
          opacity: _stopped ? 1 : 0,
          duration: Motion.of(context).slow,
          curve: MotionTokens.enter,
          child: Column(children: [
            Text(
              'draw.won'.tr(namedArgs: {
                'label': widget.winner?.label ?? '–',
                'amount': money(widget.pot, bangla: bangla),
              }),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            if (widget.winner != null && widget.winner!.owner.isNotEmpty)
              Text(widget.winner!.owner, style: TextStyle(fontSize: 13.5, color: p.muted)),
          ]),
        ),
      ]),
    );
  }
}
